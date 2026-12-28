<#
Keystroke claim check for Reliable Checklist Macro. The Store listing says "Never records your keystrokes"
(apps/macro-recorder/store/listing.json). The owner's item of 2026-12-26 (work log, 16:12 entry) asked for a check or a
wording change for this claim; this drive is the check.

Two parts:
  1. Static, on the published exe and on the app's source. The app must not name a keyboard-capture or input-injection
     function: hooks (SetWindowsHookEx, CallNextHookEx), key state (GetAsyncKeyState, GetKeyState, GetKeyboardState), raw
     input, hotkeys, SendInput, keybd_event, MapVirtualKey and ToUnicode. The names are searched as ASCII, which the import
     table and the source contain. A positive control first: GetCursorPos, which the app does use, must be found, so the
     search is known to work.
  2. Run, with real key presses. The app is open and records a button in a synthetic target window (typing-target.ps1,
     topmost) by pointing at it. Then a fresh marker is typed into that window's text box while the app stays open.
     Checks: the marker reaches the target (the key presses were real); no text in the app's window holds it; no file
     under the user's data folders holds it, with the window open and after it closes. A control marker written under TEMP
     first shows that the file search finds a marker when one is there.

Checks:
  - static-control-in-exe, static-no-keyboard-api-in-exe, static-control-in-source, static-no-keyboard-api-in-source;
  - disk-control-search and control-removed: the file search finds a control marker written as UTF-8 and as UTF-16LE;
  - target-window-found, control-recorded-on-target, canary-typed-into-target, app-open-while-typing: the flow happened;
  - canary-not-in-app-window: no text element or value in the app's window holds the marker;
  - no-canary-on-disk-while-open and no-canary-on-disk-after-close: no file in the scanned folders holds the marker;
  - closed-cleanly and no-file-in-app-folders: the app closes, and creates or changes no file in its own folders.

Limits, to state with any result:
  - the static check covers the app's exe (MacroRecorder.App.exe, built without telemetry values) and its source, not the
    Windows App SDK runtime DLLs next to it, which handle keys for the app's own windows;
  - the run covers one target window and one recorded button. It shows that keys typed into another window reach neither
    the app's window nor any file. Text the user types into the app's own text box is step text, shown in the app and kept
    only while it is open; this drive does not test that path;
  - the file search reads files only, not memory, the registry, the page file or other programs' stores; it matches the
    marker as UTF-8 or UTF-16LE text; files over 16 MB are listed and not read;
  - a release build may send anonymous usage counts; this drive does not check network traffic (see the socket checks in
    the ClipBox and file-organizer drives for the method).

Usage: pwsh -File no-keystrokes.ps1 -Exe <MacroRecorder.App.exe> [-Out <folder>]
Exit code 0 means every check passed. The summary is <Out>\no-keystrokes.json and the screenshot after typing is
<Out>\macro-recorder-after-typing.png. The search skips <Out>, the drive's own output folder. No marker is printed or
written into any log: only fingerprints (SHA-256 prefixes) are.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = (Join-Path $PSScriptRoot '..\..\..\..\ui-capture\macro-recorder-no-keystrokes')
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisk.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
$Out = [IO.Path]::GetFullPath($Out)
New-Item -ItemType Directory -Force -Path $Out | Out-Null
Add-Type -Namespace MacroNoKeys -Name Mouse -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);'

# Names of keyboard-capture and input-injection functions. The W and A variants contain the same ASCII name.
$keyboardNames = @('SetWindowsHookEx', 'UnhookWindowsHookEx', 'CallNextHookEx', 'GetAsyncKeyState', 'GetKeyState',
  'GetKeyboardState', 'GetRawInputData', 'GetRawInputBuffer', 'RegisterRawInputDevices', 'RegisterHotKey', 'SendInput',
  'keybd_event', 'MapVirtualKey', 'ToUnicode')
$positiveControl = 'GetCursorPos'
$sourceFolder = Join-Path $repo 'apps\macro-recorder\src'

$checks = [Collections.Generic.List[object]]::new()
$steps = [Collections.Generic.List[object]]::new()
$result = 'failed'
$failure = ''
$app = $null
$target = $null
$targetProcess = $null
$staticRecord = $null
$controlScan = $null
$controlHitList = @()
$openScan = $null
$closedScan = $null
$diff = $null
$before = $null
$canary = New-FoundryMarker -Prefix 'MRK'
$controlMarker = New-FoundryMarker -Prefix 'MRC'
$targetTitle = 'KeystrokeTarget-' + (New-FoundryMarker -Prefix 'TGT')
$roots = @(Get-FoundryScanRoots)
$exeFolder = Split-Path -Parent $Exe
$appFolder = Join-Path $env:LOCALAPPDATA 'WindowsFoundry'
$snapshotRoots = @($roots + $exeFolder)
$excluded = @($Out)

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

function Test-NameIn([string]$Text, [string]$Name) {
  # The name as a whole function name, with an optional Ex and W or A suffix as in import tables: IdnToUnicode (a
  # domain-name function in the .NET runtime) does not count as ToUnicode, a keyboard translation function.
  [regex]::IsMatch($Text, "(?<![A-Za-z0-9_])$([regex]::Escape($Name))(?:Ex)?[AW]?(?![A-Za-z0-9_])")
}

function Find-NamesInFile([string]$Path, [string[]]$Names) {
  $text = [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($Path))
  @($Names | Where-Object { Test-NameIn $text $_ })
}

function Find-NamesInSource([string[]]$Names) {
  $files = @([IO.Directory]::GetFiles($sourceFolder, '*', [IO.SearchOption]::AllDirectories) | Where-Object {
      ($_ -match '\.(cs|xaml)$') -and ($_ -notmatch '[\\/](bin|obj)[\\/]') })
  $hits = [Collections.Generic.List[string]]::new()
  foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file)
    foreach ($name in $Names) {
      if (Test-NameIn $text $name) { $hits.Add("$([IO.Path]::GetFileName($file)): $name") }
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

Add-Type -AssemblyName WindowsBase, System.Drawing, System.Windows.Forms
Add-Type -Namespace MacroNoKeys -Name Probe -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct Pt { public int X; public int Y; }
[DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(Pt point);
[DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint processId);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hwnd, System.Text.StringBuilder text, int max);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, System.Text.StringBuilder text, int max);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hwnd, int index);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hwnd, IntPtr insertAfter, int x, int y, int cx, int cy, uint flags);
'@

function Get-PointerProbe([int]$X, [int]$Y, [int]$AppProcessId) {
  # Diagnostic only: the top-level window and the UI Automation element under the pointer, as the app would read them.
  $point = [MacroNoKeys.Probe+Pt]::new()
  $point.X = $X
  $point.Y = $Y
  $top = [MacroNoKeys.Probe]::GetAncestor([MacroNoKeys.Probe]::WindowFromPoint($point), 2)
  $processId = [uint32]0
  [void][MacroNoKeys.Probe]::GetWindowThreadProcessId($top, [ref]$processId)
  $title = [Text.StringBuilder]::new(512)
  [void][MacroNoKeys.Probe]::GetWindowText($top, $title, 512)
  $class = [Text.StringBuilder]::new(256)
  [void][MacroNoKeys.Probe]::GetClassName($top, $class, 256)
  try {
    $found = [Windows.Automation.AutomationElement]::FromPoint([System.Windows.Point]::new($X, $Y))
    $element = "$($found.Current.ControlType.ProgrammaticName) name '$($found.Current.Name)' id '$($found.Current.AutomationId)' pid $($found.Current.ProcessId)"
  } catch {
    $element = "error: $($_.Exception.Message)"
  }
  $topmost = [bool]([MacroNoKeys.Probe]::GetWindowLong($top, -20) -band 0x8)
  "top window title '$($title.ToString())' class '$($class.ToString())' pid $processId (app: $($processId -eq $AppProcessId)) topmost $topmost; element $element"
}

function Save-ScreenImage([string]$Path) {
  $bounds = [Windows.Forms.Screen]::PrimaryScreen.Bounds
  $bitmap = [Drawing.Bitmap]::new($bounds.Width, $bounds.Height)
  $graphics = [Drawing.Graphics]::FromImage($bitmap)
  try {
    $graphics.CopyFromScreen($bounds.Location, [Drawing.Point]::Empty, $bounds.Size)
    $bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
  } finally {
    $graphics.Dispose()
    $bitmap.Dispose()
  }
}

try {
  # 1. Static checks: the exe and the source name no keyboard-capture or input-injection function.
  $exeFound = @(Find-NamesInFile $Exe $keyboardNames)
  $exeControl = @(Find-NamesInFile $Exe @($positiveControl)).Count
  $sourceAll = Find-NamesInSource $keyboardNames
  $sourceControl = (Find-NamesInSource @($positiveControl)).Hits.Count
  $staticRecord = [ordered]@{
    namesChecked = $keyboardNames; exeHits = $exeFound; sourceHits = $sourceAll.Hits; sourceFiles = $sourceAll.Files
    positiveControl = $positiveControl
  }
  Add-Check 'static-control-in-exe' ($exeControl -ge 1) "$positiveControl (used by the app) found in the exe: $($exeControl -ge 1)"
  Add-Check 'static-no-keyboard-api-in-exe' ($exeFound.Count -eq 0) "$($exeFound.Count) of $($keyboardNames.Count) names found$(if ($exeFound) { ': ' + ($exeFound -join ', ') })"
  Add-Check 'static-control-in-source' ($sourceControl -ge 1 -and $sourceAll.Files -ge 1) "$($sourceAll.Files) source files searched, positive control found: $($sourceControl -ge 1)"
  Add-Check 'static-no-keyboard-api-in-source' ($sourceAll.Hits.Count -eq 0) "$($sourceAll.Files) source files searched; $($sourceAll.Hits.Count) hit(s)$(if ($sourceAll.Hits) { ': ' + ($sourceAll.Hits -join ', ') })"

  # 2. Positive control for the disk search: a control marker in a folder under TEMP, once as UTF-8 and once as UTF-16LE.
  $controlDir = Join-Path $env:TEMP ('macro-claim-control-' + [guid]::NewGuid().ToString('N'))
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
  Add-Check 'disk-control-search' ($controlHitList.Count -eq 2) "$($controlHitList.Count) of the 2 control files found"
  Add-Check 'control-removed' (-not (Test-Path -LiteralPath $controlDir)) ''
  if ($controlHitList.Count -ne 2) { throw 'The disk search did not find both control files, so no-match results would not mean anything.' }

  # 3. Snapshot of the scanned folders before the app runs.
  $before = Get-FoundryTreeSnapshot -Roots $snapshotRoots -Exclude $excluded
  Write-Step 'snapshot-before' @{ files = $before.Files.Count; unreadableFolders = $before.UnreadableFolders }

  # 4. The synthetic target window, topmost, with a text box and a button.
  $targetProcess = Start-Process -FilePath 'powershell.exe' -PassThru -ArgumentList @(
    '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $PSScriptRoot 'typing-target.ps1'), '-Title', $targetTitle, '-LifetimeSeconds', '240')
  $target = Wait-TargetWindow -Title $targetTitle -Process $targetProcess
  $null = Find-FoundryElement $target 'NotesBox'
  $null = Find-FoundryElement $target 'ApproveButton'
  Add-Check 'target-window-found' $true "window found in $($target.StartupMs) ms, with its text box and button"

  # 5. Run the app, record the button under the pointer, then type into the target while the app stays open.
  $app = Start-FoundryApp -Exe $Exe
  Maximize-FoundryWindow $app
  Write-Step 'launched' @{ startupMs = $app.StartupMs }
  Invoke-FoundryButton $app 'RecordClick'
  Start-Sleep -Milliseconds 400
  $armed = Get-FoundryValue $app 'Status'
  Add-Check 'record-started' ($armed -like 'Point at the control*') $armed
  # The target must be the window under the pointer when the app reads it. It is topmost, but the app's window was
  # above it on the runner, so the target is moved to the top of the topmost band and brought to the front.
  $targetHandle = [IntPtr]$target.Window.Current.NativeWindowHandle
  $placed = [MacroNoKeys.Probe]::SetWindowPos($targetHandle, [IntPtr]::new(-1), 0, 0, 0, 0, [uint32](0x0001 -bor 0x0002 -bor 0x0040))
  Assert-FoundryForeground $target
  Write-Step 'target-placed' @{ setWindowPos = $placed; topmost = [bool]([MacroNoKeys.Probe]::GetWindowLong($targetHandle, -20) -band 0x8) }
  $approve = Find-FoundryElement $target 'ApproveButton'
  $box = Get-FoundryElementBox $approve
  if ($box.Empty) { throw 'The target button has no bounds, so the pointer cannot be placed on it.' }
  $pointX = [int](($box.Left + $box.Right) / 2)
  $pointY = [int](($box.Top + $box.Bottom) / 2)
  [void][MacroNoKeys.Mouse]::SetCursorPos($pointX, $pointY)
  Write-Step 'pointer-on-target' @{ x = $pointX; y = $pointY }
  # What is under the pointer while the app counts down and reads it. Diagnostic only, not a check.
  $probes = [Collections.Generic.List[string]]::new()
  for ($i = 0; $i -lt 8; $i++) {
    Start-Sleep -Milliseconds 500
    $probes.Add((Get-PointerProbe $pointX $pointY $app.Process.Id))
  }
  Write-Step 'pointer-probes' @{ samples = @($probes) }
  Save-ScreenImage (Join-Path $Out 'screen-at-record.png')
  $clickText = ''
  try { $clickText = Wait-FoundryText $app 'ClickStep' -Pattern '^Press ' -TimeoutMs 8000 } catch { $clickText = Get-FoundryValue $app 'ClickStep' }
  $status = Get-FoundryValue $app 'Status'
  Write-Step 'record-result' @{ status = $status; clickStep = $clickText }
  Add-Check 'control-recorded-on-target' (($clickText -match '^Press "Approve"') -and $clickText.Contains($targetTitle)) $status

  Assert-FoundryForeground $target
  (Find-FoundryElement $target 'NotesBox').SetFocus()
  Start-Sleep -Milliseconds 300
  Send-FoundryText $target $canary -SettleMs 300
  Start-Sleep -Milliseconds 300
  $typed = Get-FoundryValue $target 'NotesBox'
  Add-Check 'canary-typed-into-target' ($typed -ceq $canary) "the target's text box holds $($typed.Length) character(s)"
  Write-Step 'typed-into-target' @{ characters = $canary.Length }
  Add-Check 'app-open-while-typing' (-not $app.Process.HasExited) ''

  # 6. The app's own window must show none of it. Search every element name and value under the window.
  $appTexts = @(Get-WindowTexts $app)
  $appHits = @($appTexts | Where-Object { $_ -and $_.Contains($canary) }).Count
  Add-Check 'canary-not-in-app-window' ($appHits -eq 0) "$appHits of $($appTexts.Count) text(s) in the app window hold the marker"

  # 7. Search the scanned folders while the window is still open.
  $openScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($canary) -Exclude $excluded
  Add-Check 'no-canary-on-disk-while-open' ($openScan.Hits.Count -eq 0) (Format-Scan $openScan)
  Save-FoundryWindowImage -App $app -Path (Join-Path $Out 'macro-recorder-after-typing.png') | Out-Null

  # 8. Close the app as a user does, then search and compare again.
  Close-FoundryApp -App $app
  Add-Check 'closed-cleanly' $true ''
  Start-Sleep -Seconds 2
  $closedScan = Find-FoundryMarkerFiles -Roots $roots -Markers @($canary) -Exclude $excluded
  Add-Check 'no-canary-on-disk-after-close' ($closedScan.Hits.Count -eq 0) (Format-Scan $closedScan)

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
  if ($app -and -not $app.Process.HasExited) { Stop-FoundryApp $app }
  if ($targetProcess -and -not $targetProcess.HasExited) { Stop-Process -Id $targetProcess.Id -Force -ErrorAction SilentlyContinue }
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
    markerFingerprints = [ordered]@{ typed = Get-FoundryFingerprint $canary; control = Get-FoundryFingerprint $controlMarker }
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
    changesInScannedFolders = $changesRecord
    checks = $checks
    os = [Environment]::OSVersion.VersionString
    arch = $env:PROCESSOR_ARCHITECTURE
    ranAt = (Get-Date).ToString('o')
    steps = $steps
  }
  $summary | ConvertTo-Json -Depth 8 | Set-Content -Encoding utf8 (Join-Path $Out 'no-keystrokes.json')
  Write-Host "result: $result"
}
if ($result -ne 'passed') { exit 1 }
