<#
Claim check for Reliable Checklist Macro. Two sentences of its Store listing (apps/macro-recorder/store/listing.json,
description) are checked here:
  "Steps are kept only while the app is open."
  "Your steps and window titles are never uploaded."
The owner's item of 2026-12-26 (work log, 16:12 entry) asked for a check or a wording change for the listing claims; the
2026-12-28 08:16 entry left these two sentences for this drive.

Drives the published x64 Native AOT exe through UI Automation. ui-capture.yml builds it without telemetry values, so the
telemetry client stores and sends nothing. The flow, with fresh markers made for this run (never printed or written by
this script; only fingerprints are):
  1. A synthetic target window (typing-target.ps1, topmost, titled with a window-title marker) is captured with Capture.
  2. A manual step whose text carries a step marker is added. Its row shows the captured window title.
  3. Record puts the pointer on the target's Approve button, so the recorded click carries the window title too.
  4. The app is closed and searched, started again, and checked: the step, the target and the click must be gone.

Checks:
  - static-control-in-source, static-no-network-api-in-source, static-no-file-api-in-source: the app's own source
    (apps/macro-recorder/src) names no network or file-writing API; a positive control (GetWindowText) must be found;
  - control-sockets-seen: the socket watcher (tools/uitest/FoundryNetwork.psm1) sees a loopback connection this script opens;
  - disk-control-search, control-removed: the disk search (tools/uitest/FoundryDisk.psm1) finds control files it wrote;
  - target-window-found, target-captured, step-added, step-listed, record-started, control-recorded-on-target: the flow happened;
  - no-markers-on-disk-while-open, no-markers-on-disk-after-close, no-markers-on-disk-after-relaunch: no file in the
    scanned folders holds either marker;
  - closed-cleanly, steps-not-restored, target-and-click-not-restored: nothing is kept across a close and a start;
  - no-file-in-app-folders: the app creates or changes no file in its own folders;
  - no-socket-owned-by-app: the watcher recorded no socket owned by either app instance.

Limits, to state with any result:
  - the static search covers the app's source, not the Windows App SDK runtime that the exe links;
  - the disk search reads files only, not memory, the registry, the page file or other programs' stores; it matches the
    markers as UTF-8 or UTF-16LE text; files over 16 MB are listed and not read;
  - the socket watcher attributes sockets from the moment the drive starts watching a process id, so a socket opened
    before that is not attributed; a connection shorter than one poll interval can be missed;
  - this is the test build. A release build sends anonymous usage counts (app opens, session length; libs/Foundry.Telemetry),
    which this drive does not inspect;
  - "kept only while the app is open" is tested for a normal close and a later start, not for a crash or a power loss.

Usage: pwsh -File steps-claims.ps1 -Exe <MacroRecorder.App.exe> [-Out <folder>]
Exit code 0 means every check passed. The summary is <Out>\steps-claims.json and the screenshot with the step and the
recorded click is <Out>\macro-recorder-steps-open.png. The search skips <Out>, the drive's own output folder.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = (Join-Path $PSScriptRoot '..\..\..\..\ui-capture\macro-recorder-steps-claims')
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryNetwork.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisk.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
$Out = [IO.Path]::GetFullPath($Out)
New-Item -ItemType Directory -Force -Path $Out | Out-Null
Add-Type -Namespace MacroSteps -Name Mouse -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);'
Add-Type -Namespace MacroSteps -Name Window -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int cx, int cy, uint flags);'

$sourceFolder = Join-Path $repo 'apps\macro-recorder\src'
$checks = [Collections.Generic.List[object]]::new()
$steps = [Collections.Generic.List[object]]::new()
$result = 'failed'
$failure = ''
$app = $null
$again = $null
$target = $null
$targetProcess = $null
$watching = $false
$stepMarker = New-FoundryMarker -Prefix 'MRS'
$titleMarker = New-FoundryMarker -Prefix 'MRT'
$controlMarker = New-FoundryMarker -Prefix 'MRC'
$markers = @($stepMarker, $titleMarker)
$targetTitle = 'ClaimTarget-' + $titleMarker
$stepText = 'Check the approval window before pressing Approve. ' + $stepMarker
$roots = @(Get-FoundryScanRoots)
$exeFolder = Split-Path -Parent $Exe
$appFolder = Join-Path $env:LOCALAPPDATA 'WindowsFoundry'
$snapshotRoots = @($roots + $exeFolder)
$excluded = @($Out)
$staticRecord = $null
$controlScan = $null
$controlHitList = @()
$controlLeaf = ''
$openScan = $null
$closedScan = $null
$relaunchScan = $null
$before = $null
$diff = $null
$controlSockets = 0
$appSockets = $null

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
  "searched $($Scan.Searched) files ($megabytes MB), $($Scan.Hits.Count) with a marker, $($Scan.Unreadable.Count) unreadable, $($Scan.OverSizeLimit.Count) over 16 MB, $($Scan.UnreadableFolders) folder(s) not listed"
}

function Get-ScanRecord($Scan) {
  if (-not $Scan) { return $null }
  [ordered]@{
    searched = $Scan.Searched; megabytes = [math]::Round($Scan.Bytes / 1MB, 1); matches = @($Scan.Hits)
    unreadable = @($Scan.Unreadable); overSizeLimit = @($Scan.OverSizeLimit); unreadableFolders = $Scan.UnreadableFolders
  }
}

function Find-PatternsInSource([string[]]$Patterns) {
  $files = @([IO.Directory]::GetFiles($sourceFolder, '*', [IO.SearchOption]::AllDirectories) | Where-Object {
      ($_ -match '\.(cs|xaml)$') -and ($_ -notmatch '[\\/](bin|obj)[\\/]') })
  $hits = [Collections.Generic.List[string]]::new()
  foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file)
    foreach ($pattern in $Patterns) {
      if ([regex]::IsMatch($text, $pattern)) { $hits.Add("$([IO.Path]::GetFileName($file)): $pattern") }
    }
  }
  [pscustomobject]@{ Files = $files.Count; Hits = @($hits) }
}

function Wait-TargetWindow([string]$Title, $Process) {
  $condition = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty, $Title)
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    if ($Process.HasExited) { throw "The typing target exited with code $($Process.ExitCode)" }
    $window = [Windows.Automation.AutomationElement]::RootElement.FindFirst([Windows.Automation.TreeScope]::Children, $condition)
    if ($window) { return [pscustomobject]@{ Process = $Process; Window = $window; StartupMs = [int]$clock.ElapsedMilliseconds } }
    Start-Sleep -Milliseconds 200
  } while ($clock.Elapsed.TotalSeconds -lt 30)
  throw 'The typing target window did not appear within 30 s'
}

function Get-WindowTexts($App) {
  $all = $App.Window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
  foreach ($element in $all) {
    $element.Current.Name
    $pattern = $null
    if ($element.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) { $pattern.Current.Value }
  }
}

function Get-RowCount($App) {
  $list = Find-FoundryElement $App 'Rows'
  $itemType = [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::ListItem)
  @($list.FindAll([Windows.Automation.TreeScope]::Descendants, $itemType)).Count
}

function Get-RowMarkerCount($App, [string]$Marker) {
  $list = Find-FoundryElement $App 'Rows'
  @($list.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -like "*$Marker*" }).Count
}

try {
  # 0. Static: the app's own source names no network or file-writing API. The positive control must be found.
  $networkPatterns = @('\bHttpClient\b', '\bWebRequest\b', '\bWebClient\b', '\bTcpClient\b', '\bUdpClient\b', '\bNetworkStream\b',
    '\bStreamSocket\b', '\bDatagramSocket\b', '\bSocket\b', '\bWinHttp\w*', '\bSystem\.Net\b', '\bWindows\.Networking\b')
  $filePatterns = @('\bFile\.', '\bDirectory\.', '\bFileStream\b', '\bStreamWriter\b', '\bStreamReader\b', '\bSystem\.IO\b',
    '\bApplicationData\b', '\bStorageFile\b', '\bStorageFolder\b', '\bWindows\.Storage\b', '\bJsonSerializer\b', '\bXmlSerializer\b',
    '\bLocalSettings\b')
  $controlPattern = '\bGetWindowText\w*'
  $networkScan = Find-PatternsInSource $networkPatterns
  $fileScan = Find-PatternsInSource $filePatterns
  $controlSourceScan = Find-PatternsInSource @($controlPattern)
  $staticRecord = [ordered]@{
    sourceFiles = $networkScan.Files; networkPatterns = $networkPatterns; networkHits = $networkScan.Hits
    filePatterns = $filePatterns; fileHits = $fileScan.Hits; positiveControl = $controlPattern
    positiveControlFiles = $controlSourceScan.Hits.Count
  }
  Add-Check 'static-control-in-source' ($networkScan.Files -ge 1 -and $controlSourceScan.Hits.Count -ge 1) "$($networkScan.Files) source files searched; positive control found in $($controlSourceScan.Hits.Count) file(s)"
  Add-Check 'static-no-network-api-in-source' ($networkScan.Hits.Count -eq 0) "$($networkScan.Hits.Count) hit(s)$(if ($networkScan.Hits) { ': ' + ($networkScan.Hits -join ', ') })"
  Add-Check 'static-no-file-api-in-source' ($fileScan.Hits.Count -eq 0) "$($fileScan.Hits.Count) hit(s)$(if ($fileScan.Hits) { ': ' + ($fileScan.Hits -join ', ') })"

  # 1. Positive control for the socket watcher: a loopback connection this script opens and holds for 200 ms.
  Start-FoundrySocketWatch
  $watching = $true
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

  # 2. Positive control for the disk search: control files written under TEMP, once as UTF-8 and once as UTF-16LE.
  Add-Check 'scan-roots-found' ($roots.Count -ge 1) "$($roots.Count) folder(s) searched"
  if ($roots.Count -lt 1) { throw 'No folder to search was found.' }
  $controlDir = Join-Path $env:TEMP ('steps-claim-control-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $controlDir | Out-Null
  try {
    [IO.File]::WriteAllText((Join-Path $controlDir 'control-utf8.txt'), "control $controlMarker", [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $controlDir 'control-utf16.txt'), "control $controlMarker", [Text.Encoding]::Unicode)
    $controlScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($controlMarker) -Exclude $excluded
  } finally {
    Remove-Item -LiteralPath $controlDir -Recurse -Force -ErrorAction SilentlyContinue
  }
  # Matched by folder and file names, not full paths: the scan's paths and this script's can differ in form.
  $controlLeaf = Split-Path -Leaf $controlDir
  $controlHitList = @($controlScan.Hits | Where-Object { (Split-Path -Leaf (Split-Path -Parent $_)) -eq $controlLeaf -and (Split-Path -Leaf $_) -in @('control-utf8.txt', 'control-utf16.txt') })
  Add-Check 'disk-control-search' ($controlHitList.Count -eq 2) "$($controlHitList.Count) of the 2 control files found"
  Add-Check 'control-removed' (-not (Test-Path -LiteralPath $controlDir)) ''
  if ($controlHitList.Count -ne 2) { throw 'The disk search did not find both control files, so no-match results would not mean anything.' }

  # 3. Snapshot of the scanned folders before the app runs.
  $before = Get-FoundryTreeSnapshot -Roots $snapshotRoots -Exclude $excluded
  Write-Step 'snapshot-before' @{ files = $before.Files.Count; unreadableFolders = $before.UnreadableFolders }

  # 4. The synthetic target window: topmost, with a text box and an Approve button.
  $targetProcess = Start-Process -FilePath 'powershell.exe' -PassThru -ArgumentList @(
    '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'typing-target.ps1'), '-Title', $targetTitle, '-LifetimeSeconds', '600')
  $target = Wait-TargetWindow -Title $targetTitle -Process $targetProcess
  $null = Find-FoundryElement $target 'ApproveButton'
  Add-Check 'target-window-found' $true "window found in $($target.StartupMs) ms, with its button"

  # 5. Run the app and capture the target. Capture waits 3 s and then reads the foreground window, so the target is raised first.
  $app = Start-FoundryApp -Exe $Exe
  Maximize-FoundryWindow $app
  Watch-FoundryProcess -Id $app.Process.Id
  Write-Step 'launched' @{ startupMs = $app.StartupMs }
  Invoke-FoundryButton $app 'Capture'
  Assert-FoundryForeground $target
  $captured = ''
  try { $captured = Wait-FoundryText $app 'Target' -Pattern '\| PID \d+' -TimeoutMs 30000 } catch { $captured = '' }
  Add-Check 'target-captured' ($captured -like "*$titleMarker*") (Get-FoundryValue $app 'Status')

  # 6. Add a manual step with the step marker. Its row must show the captured window title.
  Wait-FoundryEnabled $app 'Add'
  Set-FoundryValue $app 'Instruction' $stepText
  Invoke-FoundryButton $app 'Add'
  Start-Sleep -Milliseconds 400
  $added = Get-FoundryValue $app 'Status'
  Add-Check 'step-added' ($added -eq 'Manual step added.') $added
  $stepRows = Get-RowMarkerCount $app $stepMarker
  $titleRows = Get-RowMarkerCount $app $titleMarker
  Add-Check 'step-listed' ($stepRows -ge 1 -and $titleRows -ge 1) "$stepRows row element(s) hold the step marker, $titleRows hold the window-title marker"
  Write-Step 'step-added' @{ rowsWithStep = $stepRows; rowsWithTitle = $titleRows }

  # 7. Record the Approve button under the pointer. The target is raised first so that it is the window under the pointer.
  Invoke-FoundryButton $app 'RecordClick'
  Start-Sleep -Milliseconds 400
  $armed = Get-FoundryValue $app 'Status'
  Add-Check 'record-started' ($armed -like 'Point at the control*') $armed
  $targetHandle = [IntPtr]$target.Window.Current.NativeWindowHandle
  $placed = [MacroSteps.Window]::SetWindowPos($targetHandle, [IntPtr]::new(-1), 0, 0, 0, 0, [uint32](0x0001 -bor 0x0002 -bor 0x0040))
  Assert-FoundryForeground $target
  $approve = Find-FoundryElement $target 'ApproveButton'
  $box = Get-FoundryElementBox $approve
  if ($box.Empty) { throw 'The target button has no bounds, so the pointer cannot be placed on it.' }
  $pointX = [int](($box.Left + $box.Right) / 2)
  $pointY = [int](($box.Top + $box.Bottom) / 2)
  [void][MacroSteps.Mouse]::SetCursorPos($pointX, $pointY)
  Write-Step 'pointer-on-target' @{ setWindowPos = $placed }
  Start-Sleep -Seconds 4
  $clickText = ''
  try { $clickText = Wait-FoundryText $app 'ClickStep' -Pattern '^Press ' -TimeoutMs 8000 } catch { $clickText = Get-FoundryValue $app 'ClickStep' }
  Add-Check 'control-recorded-on-target' (($clickText -match '^Press "Approve"') -and $clickText.Contains($titleMarker)) (Get-FoundryValue $app 'Status')

  # 8. While the app is open, search the scanned folders for both markers, then keep a screenshot of the app.
  $openScan = Find-FoundryMarkerFiles -Roots $roots -Markers $markers -Exclude $excluded
  Add-Check 'no-markers-on-disk-while-open' ($openScan.Hits.Count -eq 0) (Format-Scan $openScan)
  Save-FoundryWindowImage -App $app -Path (Join-Path $Out 'macro-recorder-steps-open.png') | Out-Null

  # 9. Close the app as a user does, then search again.
  Close-FoundryApp -App $app
  Add-Check 'closed-cleanly' $app.Process.HasExited ''
  Start-Sleep -Seconds 2
  $closedScan = Find-FoundryMarkerFiles -Roots $roots -Markers $markers -Exclude $excluded
  Add-Check 'no-markers-on-disk-after-close' ($closedScan.Hits.Count -eq 0) (Format-Scan $closedScan)

  # 10. Start the app again. The step, the target and the recorded click must not be there.
  $again = Start-FoundryApp -Exe $Exe
  Maximize-FoundryWindow $again
  Watch-FoundryProcess -Id $again.Process.Id
  Start-Sleep -Seconds 2
  $relaunchTexts = @(Get-WindowTexts $again)
  $relaunchHits = @($relaunchTexts | Where-Object { $_ -and ($_.Contains($stepMarker) -or $_.Contains($titleMarker)) }).Count
  $rowsAfter = Get-RowCount $again
  Add-Check 'steps-not-restored' ($relaunchHits -eq 0 -and $rowsAfter -eq 0) "$relaunchHits of $($relaunchTexts.Count) text(s) hold a marker; $rowsAfter list row(s)"
  $targetDefault = (Get-FoundryValue $again 'Target') -eq 'No target captured'
  $clickDefault = (Get-FoundryValue $again 'ClickStep') -eq 'No click recorded'
  Add-Check 'target-and-click-not-restored' ($targetDefault -and $clickDefault) "target shows its default: $targetDefault; click shows its default: $clickDefault"
  $relaunchScan = Find-FoundryMarkerFiles -Roots $roots -Markers $markers -Exclude $excluded
  Add-Check 'no-markers-on-disk-after-relaunch' ($relaunchScan.Hits.Count -eq 0) (Format-Scan $relaunchScan)
  Close-FoundryApp -App $again

  # 11. Sockets owned by either app instance, as the watcher recorded them while each instance ran.
  $appSockets = @(Get-FoundrySockets -ProcessId $app.Process.Id).Count + @(Get-FoundrySockets -ProcessId $again.Process.Id).Count
  Add-Check 'no-socket-owned-by-app' ($appSockets -eq 0) "$appSockets socket(s) owned by the app across both sessions"

  # 12. The app writes no file in its own folders. Other changes in the scanned folders are listed, not attributed.
  $after = Get-FoundryTreeSnapshot -Roots $snapshotRoots -Exclude $excluded
  $diff = Compare-FoundryTree -Before $before -After $after
  $changedPaths = @(@($diff.Created) + @($diff.Changed))
  $inAppFolders = @($changedPaths | Where-Object { Test-FoundryUnder -Path $_ -Folders @($appFolder, $exeFolder) })
  Add-Check 'no-file-in-app-folders' ($inAppFolders.Count -eq 0) "$($inAppFolders.Count) created or changed in the app's folders"
  Write-Host "other changes in the scanned folders, not attributed to the app: $(@($diff.Created).Count) created, $(@($diff.Changed).Count) changed, $(@($diff.Removed).Count) removed"
}
catch {
  $failure = $_.Exception.Message
  Write-Host "FAILED: $failure"
}
finally {
  if ($again -and -not $again.Process.HasExited) { Stop-FoundryApp $again }
  if ($app -and -not $app.Process.HasExited) { Stop-FoundryApp $app }
  if ($targetProcess -and -not $targetProcess.HasExited) { Stop-Process -Id $targetProcess.Id -Force -ErrorAction SilentlyContinue }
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
    markerFingerprints = [ordered]@{ step = (Get-FoundryFingerprint $stepMarker); windowTitle = (Get-FoundryFingerprint $titleMarker); control = (Get-FoundryFingerprint $controlMarker) }
    staticCheck = $staticRecord
    scanRoots = $roots
    diagnostics = [ordered]@{
      tempEnvironment = $env:TEMP
      controlFolderName = $controlLeaf
      controlHitFolders = @($controlHitList | ForEach-Object { Split-Path -Parent $_ } | Select-Object -Unique)
    }
    controlScan = Get-ScanRecord $controlScan
    scanWhileOpen = Get-ScanRecord $openScan
    scanAfterClose = Get-ScanRecord $closedScan
    scanAfterRelaunch = Get-ScanRecord $relaunchScan
    changesInScannedFolders = $changesRecord
    sockets = [ordered]@{ positiveControl = $controlSockets; ownedByApp = $appSockets }
    checks = $checks
    os = [Environment]::OSVersion.VersionString
    arch = $env:PROCESSOR_ARCHITECTURE
    ranAt = (Get-Date).ToString('o')
    steps = $steps
  }
  $summary | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 (Join-Path $Out 'steps-claims.json')
  Write-Host "result: $result"
}
if ($result -ne 'passed') { exit 1 }
