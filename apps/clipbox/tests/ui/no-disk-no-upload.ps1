<#
Release claim check for Private ClipBox. The Store listing says "They are never saved to disk", "Nothing is saved to disk"
and "Your snippets are never uploaded". PRODUCT.md and the owner's item of 2026-12-26 (work log, 16:12 entry) asked for a
check or a wording change; this drive is the check.

Drives the published x64 Native AOT exe through UI Automation. ui-capture.yml builds it without telemetry values, so the
telemetry client stores and sends nothing. The flow: add a snippet whose name and text carry a marker made for this run,
select it, copy it, close the window. The marker is random and never printed or written by this script (only a fingerprint).

Checks:
  - control-sockets-seen: the socket watcher (tools/uitest/FoundryNetwork.psm1) sees a loopback connection this script opens;
  - control-disk-search: the disk search (tools/uitest/FoundryDisk.psm1) finds a control marker written as UTF-8 and as
    UTF-16LE into a folder under %TEMP%; the folder is then removed (control-removed);
  - snippet-added, row-listed, preview-shows-snippet, copy-reported, clipboard-holds-snippet: the flow happened;
  - no-marker-on-disk-while-open and no-marker-on-disk-after-close: no file in the user's data folders holds the marker;
  - no-file-in-app-folders: the app creates or changes no file in %LOCALAPPDATA%\WindowsFoundry or in its exe folder;
  - no-socket-owned-by-app: the app's process owns no TCP or UDP endpoint during the session.

Limits, to state with any result:
  - the search reads files only, not memory, the registry, the page file or the clipboard history of other programs;
  - it looks for the marker as UTF-8 or UTF-16LE text, so a copy that is compressed or encrypted would not match;
  - files over 16 MB are listed as over the size limit and not read; files that cannot be opened are listed as unreadable;
  - the socket watcher learns the app's process id when its window appears, so a socket opened before that is not attributed;
  - other programs can write to the scanned folders during the run; changes outside the app's folders are listed, not attributed;
  - this is the test build. The release build keeps an install id and an anonymous usage queue under
    %LOCALAPPDATA%\WindowsFoundry\<slug>\telemetry (libs/Foundry.Telemetry), so "nothing is saved to disk" as worded for the
    release is not established by this drive; the wording decision is in PRODUCT.md.

Usage: pwsh -File no-disk-no-upload.ps1 -Exe <Clipbox.App.exe> [-Out <folder>]
Exit code 0 means every check passed. The summary is <Out>\no-disk-no-upload.json, and the screenshot after the copy is
<Out>\clipbox-after-copy.png. The search skips <Out>, the drive's own output folder.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = (Join-Path $PSScriptRoot '..\..\..\..\ui-capture\clipbox-no-disk-no-upload')
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryNetwork.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisk.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
$Out = [IO.Path]::GetFullPath($Out)
New-Item -ItemType Directory -Force -Path $Out | Out-Null

$checks = [Collections.Generic.List[object]]::new()
$steps = [Collections.Generic.List[object]]::new()
$result = 'failed'
$failure = ''
$app = $null
$watching = $false
$marker = New-FoundryMarker -Prefix 'CBX'
$controlMarker = New-FoundryMarker -Prefix 'CBC'
$roots = @(Get-FoundryScanRoots)
$exeFolder = Split-Path -Parent $Exe
$appFolder = Join-Path $env:LOCALAPPDATA 'WindowsFoundry'
$snapshotRoots = @($roots + $exeFolder)
$excluded = @($Out)
$controlScan = $null
$openScan = $null
$closedScan = $null
$diff = $null
$controlSockets = 0
$appSockets = 0

function Add-Check([string]$Name, [bool]$Passed, [string]$Detail = '') {
  $checks.Add([ordered]@{ name = $Name; passed = $Passed; detail = $Detail })
  $verdict = if ($Passed) { 'PASS' } else { 'FAIL' }
  $suffix = if ($Detail) { " ($Detail)" } else { '' }
  Write-Host "${Name}: $verdict$suffix"
}

function Write-Step([string]$Name, [hashtable]$Data = @{}) {
  $entry = [ordered]@{ step = $Name; at = (Get-Date).ToString('o') }
  foreach ($key in $Data.Keys) { $entry[$key] = $Data[$key] }
  $steps.Add($entry)
  Write-Host "step: $Name"
}

function Format-Scan($Scan) {
  $megabytes = [math]::Round($Scan.Bytes / 1MB, 1)
  "searched $($Scan.Searched) files ($megabytes MB), $($Scan.Hits.Count) with the marker, $($Scan.Unreadable.Count) unreadable, $($Scan.OverSizeLimit.Count) over 16 MB, $($Scan.UnreadableFolders) folder(s) not listed"
}

function Get-ScanRecord($Scan) {
  if (-not $Scan) { return $null }
  [ordered]@{
    searched = $Scan.Searched; megabytes = [math]::Round($Scan.Bytes / 1MB, 1); matches = @($Scan.Hits)
    unreadable = @($Scan.Unreadable); overSizeLimit = @($Scan.OverSizeLimit); unreadableFolders = $Scan.UnreadableFolders
  }
}

try {
  Start-FoundrySocketWatch
  $watching = $true

  # 1. Positive control for the socket watcher: a loopback connection this script opens and holds for 200 ms.
  Watch-FoundryProcess -Id $PID
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
  $listener.Start()
  $client = [Net.Sockets.TcpClient]::new()
  $client.Connect([Net.IPAddress]::Loopback, $listener.LocalEndpoint.Port)
  $accepted = $listener.AcceptTcpClient()
  Start-Sleep -Milliseconds 200
  $accepted.Close(); $client.Close(); $listener.Stop()
  Unwatch-FoundryProcess -Id $PID
  $controlSockets = @(Get-FoundrySockets -ProcessId $PID | Where-Object { $_.Protocol -eq 'TCP' -and $_.State -eq 'ESTABLISHED' }).Count
  Add-Check 'control-sockets-seen' ($controlSockets -ge 2) "$controlSockets of the 2 ends of the loopback connection"
  if ($controlSockets -lt 2) { throw 'The socket watcher did not see the loopback connection, so no-socket results would not mean anything.' }

  # 2. Positive control for the disk search: a control marker in a folder under TEMP, once as UTF-8 and once as UTF-16LE.
  Add-Check 'scan-roots-found' ($roots.Count -ge 1) "$($roots.Count) folder(s) searched"
  if ($roots.Count -lt 1) { throw 'No folder to search was found.' }
  $controlDir = Join-Path $env:TEMP ('clipbox-claim-control-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $controlDir | Out-Null
  try {
    [IO.File]::WriteAllText((Join-Path $controlDir 'control-utf8.txt'), "control $controlMarker", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $controlDir 'control-utf16.txt'), "control $controlMarker", [Text.Encoding]::Unicode)
    $controlScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($controlMarker) -Exclude $excluded
  } finally {
    Remove-Item -LiteralPath $controlDir -Recurse -Force -ErrorAction SilentlyContinue
  }
  # The control files are matched by their folder and file names, not by a full path: the scan's paths and this
  # script's paths can differ in form (for example the short TEMP name), and the names are unique to this run.
  $controlLeaf = Split-Path -Leaf $controlDir
  $controlHitList = @($controlScan.Hits | Where-Object { (Split-Path -Leaf (Split-Path -Parent $_)) -eq $controlLeaf -and (Split-Path -Leaf $_) -in @('control-utf8.txt', 'control-utf16.txt') })
  $controlHits = $controlHitList.Count
  Add-Check 'control-disk-search' ($controlHits -eq 2) "$controlHits of the 2 control files found"
  Add-Check 'control-removed' (-not (Test-Path -LiteralPath $controlDir)) ''
  if ($controlHits -ne 2) { throw 'The disk search did not find both control files, so no-match results would not mean anything.' }

  # 3. Snapshot of the scanned folders before the app runs.
  $before = Get-FoundryTreeSnapshot -Roots $snapshotRoots -Exclude $excluded
  Write-Step 'snapshot-before' @{ files = $before.Files.Count; unreadableFolders = $before.UnreadableFolders }

  # 4. Run the app and do the flow through its window.
  $app = Start-FoundryApp -Exe $Exe
  Maximize-FoundryWindow $app
  Watch-FoundryProcess -Id $app.Process.Id
  Write-Step 'launched' @{ startupMs = $app.StartupMs }
  Set-FoundryValue $app 'SnippetName' "Claim check $marker"
  Set-FoundryValue $app 'Body' "Synthetic text $marker. Not a password."
  (Find-FoundryElement $app 'Add snippet' -ByName).GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
  Start-Sleep -Milliseconds 400
  $added = Get-FoundryValue $app 'Status'
  Add-Check 'snippet-added' ($added -eq 'Snippet added.') $added

  $list = Find-FoundryElement $app 'Rows'
  $itemType = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::ListItem)
  $items = @($list.FindAll([Windows.Automation.TreeScope]::Descendants, $itemType))
  # The row's text may sit on the item or on a child element, so every element under the list is checked.
  $listedText = @($list.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -like "*$marker*" }).Count
  Add-Check 'row-listed' ($listedText -ge 1) "$($items.Count) row(s) in the list"
  if ($items.Count -gt 0) {
    $items[0].GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Select()
    Start-Sleep -Milliseconds 300
  }
  $preview = Get-FoundryValue $app 'Preview'
  Add-Check 'preview-shows-snippet' ($preview -like "*$marker*") ''

  Invoke-FoundryButton $app 'Copy'
  Start-Sleep -Milliseconds 500
  $copyStatus = Get-FoundryValue $app 'Status'
  Add-Check 'copy-reported' ($copyStatus -like 'Copied*') $copyStatus
  $clipboardHasMarker = $false
  for ($attempt = 0; $attempt -lt 5 -and -not $clipboardHasMarker; $attempt++) {
    Start-Sleep -Milliseconds 300
    $clipboardHasMarker = [bool]((Get-FoundryClipboardText) -like "*$marker*")
  }
  Add-Check 'clipboard-holds-snippet' $clipboardHasMarker ''
  Write-Step 'copied' @{ status = $copyStatus }

  # 5. Search the scanned folders while the window is still open.
  $openScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($marker) -Exclude $excluded
  Add-Check 'no-marker-on-disk-while-open' ($openScan.Hits.Count -eq 0) (Format-Scan $openScan)
  Save-FoundryWindowImage -App $app -Path (Join-Path $Out 'clipbox-after-copy.png')

  # 6. Close the window as a user does, then search and compare again.
  Close-FoundryApp -App $app
  Add-Check 'closed-cleanly' $true ''
  Start-Sleep -Seconds 2
  $closedScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($marker) -Exclude $excluded
  Add-Check 'no-marker-on-disk-after-close' ($closedScan.Hits.Count -eq 0) (Format-Scan $closedScan)

  $after = Get-FoundryTreeSnapshot -Roots $snapshotRoots -Exclude $excluded
  $diff = Compare-FoundryTree -Before $before -After $after
  $changedPaths = @(@($diff.Created) + @($diff.Changed))
  $inAppFolders = @($changedPaths | Where-Object { Test-FoundryUnder -Path $_ -Folders @($appFolder, $exeFolder) })
  Add-Check 'no-file-in-app-folders' ($inAppFolders.Count -eq 0) "$($inAppFolders.Count) created or changed in the app's folders"
  Write-Host "other changes in the scanned folders, not attributed to the app: $(@($diff.Created).Count) created, $(@($diff.Changed).Count) changed, $(@($diff.Removed).Count) removed"

  $appSockets = @(Get-FoundrySockets -ProcessId $app.Process.Id).Count
  Add-Check 'no-socket-owned-by-app' ($appSockets -eq 0) "$appSockets socket(s) owned by the app during the session"
}
catch {
  $failure = $_.Exception.Message
  Write-Host "FAILED: $failure"
}
finally {
  if ($app -and -not $app.Process.HasExited) { Stop-FoundryApp $app }
  if ($watching) {
    try { Stop-FoundrySocketWatch } catch {
      $watchFailure = "The socket watcher failed: $($_.Exception.Message)"
      $failure = if ($failure) { "$failure; $watchFailure" } else { $watchFailure }
    }
  }
  $failedChecks = @($checks | Where-Object { -not $_.passed }).Count
  $result = if (-not $failure -and $failedChecks -eq 0) { 'passed' } else { 'failed' }
  $changesRecord = $null
  if ($diff) {
    $changesRecord = [ordered]@{
      created = @($diff.Created).Count; changed = @($diff.Changed).Count; removed = @($diff.Removed).Count
      sample = @(@($diff.Created) + @($diff.Changed) | Select-Object -First 40)
    }
  }
  $summary = [ordered]@{
    result = $result
    failure = $failure
    exe = $Exe
    build = 'published x64 Native AOT exe, built without telemetry values (ui-capture.yml)'
    markerFingerprints = [ordered]@{ app = Get-FoundryFingerprint $marker; control = Get-FoundryFingerprint $controlMarker }
    scanRoots = $roots
    diagnostics = [ordered]@{
      tempEnvironment = $env:TEMP
      controlFolderName = $controlLeaf
      controlHitFolders = @($controlHitList | ForEach-Object { Split-Path -Parent $_ } | Select-Object -Unique)
    }
    controlScan = Get-ScanRecord $controlScan
    scanWhileOpen = Get-ScanRecord $openScan
    scanAfterClose = Get-ScanRecord $closedScan
    changesInScannedFolders = $changesRecord
    sockets = [ordered]@{ positiveControl = $controlSockets; ownedByApp = $appSockets }
    checks = $checks
    os = [Environment]::OSVersion.VersionString
    arch = $env:PROCESSOR_ARCHITECTURE
    ranAt = (Get-Date).ToString('o')
    steps = $steps
  }
  $summary | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 (Join-Path $Out 'no-disk-no-upload.json')
  Write-Host "result: $result"
}
if ($result -ne 'passed') { exit 1 }
