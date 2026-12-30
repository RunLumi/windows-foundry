<#
Keyboard-only check of the core task for Command Doctor (accessibility gate: keyboard and accessible names).

Drives the published exe with real key presses only (SendInput: Tab, Shift+Tab, Enter, Space, Escape and typed text).
UI Automation reads which element has keyboard focus, the diagnosis, the status line and the PATH summary, and lists
controls without an accessible name. No pattern is invoked to change the app. The window is closed with the app's own
close, not a key press. Steps:
  0. At launch focus must be on Command, the first field: keyboard users start there, not on the unnamed window root.
  1. Tab forward through the window and then Shift+Tab back. The order must be a closed loop: Settings, Command, Shell,
     Working folder, Diagnose, Observed, Diagnosis, the PATH review header, and back to Settings. Each stop must be inside
     the app and named.
  2. Tab to Command, type "cmd" and press Enter there. The diagnosis must appear, the status line must say that nothing
     was run, and focus must stay on Command.
  3. Tab to Diagnose and press Enter. The diagnosis must finish and focus must stay on Diagnose (the button stays enabled
     while it runs).
  4. Tab to Copy report and press Enter. The status line must say the report was copied, and focus must stay on it.
  5. Tab to the PATH review header and expand it with Enter (Space is tried when Enter does not expand it). Tab to Refresh
     and press Enter: the summary must report the user entries. Tab must then reach the user PATH field.
  6. Tab to Settings and press Enter: focus must enter the flyout on the usage switch, or on the privacy link when the
     switch is disabled (a build without telemetry values). Escape must return focus to Settings.
  7. Every interactive control in the window must have an accessible name (Get-FoundryAccessibilityIssues), and every
     focus stop the drive reached must be named.
  8. Close the window with the app's own close and check that the process exits.

Focus that another process takes between two presses is not counted as a press: the drive brings the app back with no key
sent, reads the focus again and lists each loss in focusLeftApp (the process and the control that held focus). On GitHub
Actions, or with -FocusDrill, it also takes the foreground away once before step 6 (focusDrill), so this recovery runs in CI.

At -ScalePercent other than 100 the display's scale is set for the run and restored afterwards. The app must report
96 x scale / 100 dpi on its launch capture (launch.png), so a run at another scale fails rather than testing the wrong size.
dpi-scale-gates.ps1 runs it at 150% on a 1920 x 1080 display.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app under test is the installed one, activated
through the shell with its package identity. tools/msix-smoke.ps1 -Drive passes it. Without it the exe is started directly.

Usage: powershell -File keyboard-only.ps1 -Exe <PathLens.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-ScalePercent 100] [-FocusDrill]
Writes keyboard-only.json and trace.log to <Out> (on GitHub Actions: ui-capture\path-lens\keyboard-only, which the
workflow uploads) and prints the summary. Exit code 0 means every check passed.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = '',
  [ValidateRange(100, 300)][int]$ScalePercent = 100,
  [string]$AppUserModelId = '',
  [switch]$FocusDrill
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
if (-not $Out) {
  $Out = if ($env:GITHUB_ACTIONS) { Join-Path $repo 'ui-capture\path-lens\keyboard-only' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-keyboard' }
}
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path

$problems = New-Object System.Collections.Generic.List[string]
$stops = New-Object System.Collections.Generic.List[object]
$summary = [ordered]@{ exe = $Exe; appUserModelId = $AppUserModelId }

function Write-Trace([string]$Message) {
  Add-Content -LiteralPath (Join-Path $Out 'trace.log') -Value ('{0:HH:mm:ss.fff} {1}' -f (Get-Date), $Message)
}

# A focus stop as a short key: its AutomationId, or its name when the control has none.
function Get-StopKey($Focus) {
  if ($Focus.AutomationId) { return [string]$Focus.AutomationId }
  return "name:$($Focus.Name)"
}

function Add-Stop([string]$Step, $App) {
  $f = Get-FoundryFocus $App
  $stops.Add([pscustomobject]@{ step = $Step; id = $f.AutomationId; name = $f.Name; type = $f.Type; enabled = $f.Enabled; inApp = $f.InApp })
  return $f
}

function Test-Wanted($Focus, [string]$Id, [string]$NamePattern) {
  if (-not $Focus.InApp) { return $false }
  if ($Id) { return ($Focus.AutomationId -eq $Id) }
  return ($Focus.Name -match $NamePattern)
}

# Focus that another process takes between two presses, with the process that held it: evidence, and the input for the next key.
$focusLeft = New-Object System.Collections.Generic.List[object]

# Presses Tab until focus is on the wanted stop (an AutomationId, or a name pattern). Throws when it is not reached.
function Reach-Stop($App, [string]$Step, [string]$Id = '', [string]$NamePattern = '', [int]$MaxPresses = 12) {
  # Every stop Tab passes over is logged too, so a control without a name is reported even when it is not the target.
  for ($i = 0; $i -le $MaxPresses; $i++) {
    $f = Get-FoundryFocus $App
    if (-not $f.InApp) {
      # Another process holds focus: on windows-11-arm a shell pane took it between two Tabs (msix-package run 52657651925).
      # Bring the app back and continue from the focus it reports. Sending the next Tab from the press count would skip a stop.
      $focusLeft.Add([pscustomobject]@{ step = "$Step, press $i"; process = $f.ProcessName; type = $f.Type; name = $f.Name })
      Write-Trace "focus left the app at '$Step, press $i': $($f.ProcessName) $($f.Type) '$($f.Name)'"
      $f = Restore-FoundryFocus $App
      if (-not $f.InApp) { throw "${Step}: focus stayed in $($f.ProcessName) ($($f.Type) '$($f.Name)') after the app was brought back" }
      Write-Trace "focus back in the app at '$Step': '$($f.Name)' ($($f.AutomationId))"
    }
    if (Test-Wanted $f $Id $NamePattern) { return $f }
    if ($i -lt $MaxPresses) { Send-FoundryKey $App Tab; $null = Add-Stop "$Step, press $($i + 1)" $App }
  }
  $want = if ($Id) { $Id } else { "a name matching '$NamePattern'" }
  throw "${Step}: Tab did not reach $want within $MaxPresses presses; focus is on '$($f.Name)' ($($f.AutomationId))"
}

function Wait-Focus($App, [string]$Id, [int]$TimeoutMs = 3000) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $f = Get-FoundryFocus $App
    if ($f.AutomationId -eq $Id) { return $f }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $f
}

function Wait-FlyoutFocus($App, [int]$TimeoutMs = 3000) {
  # Focus inside the flyout: the usage switch when it is enabled, otherwise the privacy link.
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $f = Get-FoundryFocus $App
    if ($f.AutomationId -eq 'ShareUsageToggle' -or $f.Name -eq 'Privacy policy') { return $f }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $f
}

function Test-Text($App, [string]$Id, [string]$Pattern, [int]$TimeoutMs = 30000) {
  try { $null = Wait-FoundryText -App $App -Id $Id -Pattern $Pattern -TimeoutMs $TimeoutMs; return $true } catch { return $false }
}

function Wait-Value($App, [string]$Id, [string]$Expected) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $actual = Get-FoundryValue $App $Id
    if ($actual -eq $Expected) { return }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt 15000)
  $problems.Add("$Id does not hold the typed text: it holds '$actual'")
}

function Test-Order($Actual, $Expected, [string]$What) {
  if (($Actual -join ' ') -ne ($Expected -join ' ')) { $problems.Add("$What is '$($Actual -join ' ')', expected '$($Expected -join ' ')'") }
}

$app = $null
$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  $app = Start-FoundryApp -Exe $Exe -AppUserModelId $AppUserModelId
  Maximize-FoundryWindow -App $app
  Assert-FoundryForeground -App $app
  Start-Sleep -Milliseconds 500
  # The app must be drawn at the requested scale (96 dpi x scale / 100); the launch capture is kept as evidence.
  $launchShot = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['scalePercent'] = $ScalePercent
  $summary['dpi'] = $launchShot.Dpi
  $expectedDpi = [int](96 * $ScalePercent / 100)
  if ($launchShot.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launchShot.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }
  Write-Trace 'window ready'
  $launch = Get-FoundryFocus $app
  $summary['launchFocus'] = if ($launch.InApp -and $launch.AutomationId) { "$($launch.Name) ($($launch.AutomationId))" } else { 'none' }
  if (-not ($launch.InApp -and $launch.AutomationId -eq 'Command')) { $problems.Add("at launch focus is on '$($launch.Name)' ($($launch.AutomationId)), not the command box (the first field)") }

  # 1. Tab order: forward through the window, then back.
  Write-Trace 'tab order'
  $null = Reach-Stop $app 'to Settings' -Id 'SettingsButton' -MaxPresses 8
  $forward = New-Object System.Collections.Generic.List[string]
  $forward.Add((Get-StopKey (Get-FoundryFocus $app)))
  for ($i = 1; $i -le 8; $i++) { Send-FoundryKey $app Tab; $forward.Add((Get-StopKey (Add-Stop "forward $i" $app))) }
  $summary['tabOrderForward'] = $forward -join ' '
  Test-Order @($forward[0..6]) @('SettingsButton', 'Command', 'ShellChoice', 'WorkingFolder', 'Diagnose', 'Observed', 'CommandReport') 'forward Tab order'
  if ($forward[7] -notmatch '^name:.*PATH review') { $problems.Add("the stop after Diagnosis is '$($forward[7])', expected the PATH review header") }
  if ($forward[8] -ne 'SettingsButton') { $problems.Add("the 8th Tab after Settings is '$($forward[8])', expected Settings again (a closed loop)") }
  $backward = New-Object System.Collections.Generic.List[string]
  for ($i = 1; $i -le 8; $i++) { Send-FoundryKey $app Tab -Shift; $backward.Add((Get-StopKey (Add-Stop "backward $i" $app))) }
  $summary['tabOrderBackward'] = $backward -join ' '
  if ($backward[0] -notmatch '^name:.*PATH review') { $problems.Add("Shift+Tab from Settings reached '$($backward[0])', expected the PATH review header") }
  Test-Order @($backward[1..6]) @('CommandReport', 'Observed', 'Diagnose', 'WorkingFolder', 'ShellChoice', 'Command') 'backward Tab order'
  if ($backward[7] -ne 'SettingsButton') { $problems.Add("the 8th Shift+Tab is '$($backward[7])', expected Settings (a closed loop)") }

  # 2. Type a command into Command and press Enter there.
  Write-Trace 'type in Command, Enter'
  $null = Reach-Stop $app 'to Command' -Id 'Command' -MaxPresses 2
  Send-FoundryText $app 'cmd'
  Wait-Value $app 'Command' 'cmd'
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'CommandReport' 'Command Doctor report')) { $problems.Add('the diagnosis did not appear after Enter in Command') }
  if (-not (Test-Text $app 'Status' 'Nothing was run and nothing was changed')) { $problems.Add("after Enter in Command the status line says: $(Get-FoundryValue $app 'Status')") }
  $summary['reportFirstLine'] = ((Get-FoundryValue $app 'CommandReport') -split "`r?`n")[0]
  $f = Add-Stop 'after Enter in Command' $app
  if ($f.AutomationId -ne 'Command') { $problems.Add("after Enter in Command, focus is on '$($f.Name)' ($($f.AutomationId)), not Command") }

  # 3. Tab to Diagnose and press Enter: focus must stay on Diagnose.
  Write-Trace 'Diagnose by Tab and Enter'
  $null = Reach-Stop $app 'to Diagnose' -Id 'Diagnose' -MaxPresses 4
  Send-FoundryKey $app Enter -SettleMs 300
  Start-Sleep -Milliseconds 1500
  $f = Add-Stop 'after Diagnose' $app
  if (-not $f.InApp -or $f.AutomationId -ne 'Diagnose') { $problems.Add("after Enter on Diagnose, focus is on '$($f.Name)' ($($f.AutomationId); in app: $($f.InApp)), not Diagnose") }
  if (-not (Test-Text $app 'Status' 'Nothing was run and nothing was changed')) { $problems.Add("after Enter on Diagnose the status line says: $(Get-FoundryValue $app 'Status')") }
  Save-FoundryWindowImage $app (Join-Path $Out 'after-diagnose.png') | Out-Null

  # 4. Copy report: Tab to it and press Enter.
  Write-Trace 'Copy report by Tab and Enter'
  $null = Reach-Stop $app 'to Copy report' -Id 'CopyReport' -MaxPresses 4
  if (-not (Get-FoundryFocus $app).Enabled) { $problems.Add('Copy report is disabled after a diagnosis') }
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'Status' 'Report copied')) { $problems.Add("after Enter on Copy report the status line says: $(Get-FoundryValue $app 'Status')") }
  $f = Add-Stop 'after Copy report' $app
  if ($f.AutomationId -ne 'CopyReport') { $problems.Add("after Enter on Copy report, focus is on '$($f.Name)' ($($f.AutomationId)), not Copy report") }

  # 5. PATH review: Tab to its header and expand it, then Refresh.
  Write-Trace 'PATH review by keyboard'
  $null = Reach-Stop $app 'to PATH review' -NamePattern 'PATH review' -MaxPresses 6
  $expanded = $false
  foreach ($key in 'Enter', 'Space') {
    Send-FoundryKey $app $key -SettleMs 300
    try { $null = Find-FoundryElement $app 'Refresh' -ByName -TimeoutMs 2000; $expanded = $true } catch { }
    if ($expanded) { $summary['expanderKey'] = $key; break }
  }
  if (-not $expanded) { $problems.Add('neither Enter nor Space on the PATH review header showed the Refresh button') }
  if ($expanded) {
    Send-FoundryKey $app Tab
    $f = Add-Stop 'to Refresh' $app
    if ($f.Name -ne 'Refresh') { $problems.Add("Tab after the PATH review header reached '$($f.Name)' ($($f.AutomationId)), not Refresh") }
    Send-FoundryKey $app Enter -SettleMs 300
    if (-not (Test-Text $app 'Summary' '\d+ user entries')) { $problems.Add("the PATH summary does not report the user entries; it says: $(Get-FoundryValue $app 'Summary')") }
    $summary['pathSummary'] = Get-FoundryValue $app 'Summary'
    $null = Reach-Stop $app 'to User PATH' -Id 'UserPath' -MaxPresses 4
    $null = Add-Stop 'User PATH' $app
  }

  # Focus-loss drill (GitHub Actions, or -FocusDrill locally): the taskbar takes the foreground with focus where step 5 left it,
  # as a shell pane did on windows-11-arm. Step 6 must bring the app back and reach Settings from the focus it finds.
  $focusLeftBeforeDrill = $focusLeft.Count
  $drillRan = [bool]($FocusDrill -or $env:GITHUB_ACTIONS)
  if ($drillRan) {
    Write-Trace 'focus-loss drill'
    $drill = Invoke-FoundryFocusDrill $app
    $summary['focusDrill'] = "tookFocus=$($drill.TookFocus): $($drill.Reason)"
    if (-not $drill.TookFocus) { $problems.Add("the focus drill did not take focus from the app, so the recovery path was not exercised ($($drill.Reason))") }
  }

  # 6. Settings flyout: Enter opens it, Tab reaches the privacy link, Escape returns focus to Settings.
  Write-Trace 'Settings flyout'
  $null = Reach-Stop $app 'to Settings' -Id 'SettingsButton' -MaxPresses 14
  if ($drillRan -and $focusLeft.Count -le $focusLeftBeforeDrill) { $problems.Add('the first step after the focus drill saw no focus loss, so the recovery path did not run') }
  Send-FoundryKey $app Enter -SettleMs 300
  $first = Wait-FlyoutFocus $app
  $null = Add-Stop 'Settings opened' $app
  if ($first.AutomationId -eq 'ShareUsageToggle') {
    Send-FoundryKey $app Tab
    $link = Add-Stop 'flyout after Tab' $app
    if ($link.Name -ne 'Privacy policy') { $problems.Add("Tab in the flyout reached '$($link.Name)' ($($link.AutomationId)), not the privacy link") }
    $summary['flyoutFirstStop'] = 'usage switch'
  } elseif ($first.Name -eq 'Privacy policy') {
    $summary['flyoutFirstStop'] = 'privacy link (the switch is disabled or skipped)'
  } else {
    $summary['flyoutFirstStop'] = "other: $($first.Name) ($($first.AutomationId))"
    $problems.Add("Enter on Settings put focus on '$($first.Name)' ($($first.AutomationId)), not the usage switch or the privacy link")
  }
  Send-FoundryKey $app Escape -SettleMs 300
  $back = Wait-Focus $app 'SettingsButton' 3000
  $null = Add-Stop 'Settings closed' $app
  if ($back.AutomationId -ne 'SettingsButton') { $problems.Add("Escape left focus on '$($back.Name)' ($($back.AutomationId)), not Settings") }

  # 7. Names: every interactive control in the window, and every focus stop the drive reached.
  Write-Trace 'names'
  $issues = @(Get-FoundryAccessibilityIssues $app)
  $summary['accessibilityIssues'] = @($issues | ForEach-Object { "$($_.Issue) $($_.Type) $($_.AutomationId)" })
  if ($issues.Count -gt 0) { $problems.Add("$($issues.Count) interactive control(s) have no accessible name: $((@($issues | ForEach-Object { "$($_.Type) $($_.AutomationId)" })) -join ', ')") }
  $unnamed = @($stops.ToArray() | Where-Object { $_.inApp -and -not "$($_.name)".Trim() } | ForEach-Object { if ($_.id) { $_.id } else { "at step '$($_.step)'" } } | Select-Object -Unique)
  foreach ($label in $unnamed) { $problems.Add("focus stop $label has no accessible name") }

  # 8. The app's own close.
  Write-Trace 'close'
  try { Close-FoundryApp -App $app; $summary['closedByApp'] = $true } catch { $problems.Add("the window did not close: $($_.Exception.Message)") }
} catch {
  Write-Trace "drive error: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))"
  $problems.Add("drive error: $($_.Exception.Message)")
} finally {
  if ($app) { Stop-FoundryApp -App $app }
  if ($null -ne $previousScale) {
    try { Set-FoundryDpiScale -Percent $previousScale | Out-Null } catch { $problems.Add("restoring the display scale failed: $($_.Exception.Message)") }
  }
}

$summary['focusLeftApp'] = $focusLeft.ToArray()
$summary['stops'] = $stops.ToArray()
$summary['problems'] = $problems.ToArray()
$summary['result'] = if ($problems.Count -eq 0) { 'passed' } else { 'failed' }
Write-Trace "summary: $($summary['result'])"
$json = $summary | ConvertTo-Json -Depth 6
Set-Content -LiteralPath (Join-Path $Out 'keyboard-only.json') -Value $json -Encoding utf8
Write-Host $json
Write-Host "Command Doctor keyboard-only drive: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems.ToArray()) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
