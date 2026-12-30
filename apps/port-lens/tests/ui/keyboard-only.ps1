<#
Keyboard-only check of the core task for Port Doctor (accessibility gate: keyboard and accessible names).

Drives the published exe with real key presses only (SendInput: Tab, Shift+Tab, Enter, Down, Escape, Ctrl+A and typed text).
UI Automation reads which element has keyboard focus, the status line, the report and the endpoint filter, and lists controls
without an accessible name. No pattern is invoked to change the app. The window is closed with the app's own close, not a key
press. Steps:
  0. At launch focus must be on Refresh, the first action: the endpoint list stays empty until a snapshot is read.
  1. Tab forward through the window and then Shift+Tab back. Before a snapshot the order must be a closed loop: Settings,
     Filter, Refresh, Problem type, Address, Port, Diagnostic evidence, and back to Settings. Diagnose and Copy report are
     disabled before a snapshot, and the endpoint list is a Tab stop only once it has rows. Each stop must be inside the app and named.
  2. Enter on Refresh reads the snapshot. The status line must report it, focus must stay on Refresh (a disabled button that
     has focus loses it, so the app keeps Refresh enabled while it runs), and Diagnose must be enabled.
  3. Tab to Problem type, open it with Enter, choose the second item (TCP connect) with Down and Enter. Focus must stay on it.
  4. Tab to Port, select its text with Ctrl+A and type 3901. The port must hold the typed text.
  5. Tab to Diagnose and press Enter. The report must name the request "TCP connect 127.0.0.1 port 3901", the status line must
     give a verdict, and focus must stay on Diagnose.
  6. Tab to Copy report and press Enter. The status line must say the report was copied, and focus must stay on it.
  7. Tab to Filter and type PID. The status line must count the endpoints it shows.
  8. Tab to Refresh and press Enter again: focus must stay on Refresh and the status line must report the snapshot again.
  9. Tab to Settings and press Enter: focus must enter the flyout on the usage switch, or on the privacy link when the switch is
     disabled (a build without telemetry values). Escape must return focus to Settings.
  10. Every interactive control in the window must have an accessible name (Get-FoundryAccessibilityIssues), and every focus
     stop the drive reached must be named.
  11. Close the window with the app's own close and check that the process exits.
Focus that another process takes between two presses is not counted as a press: the drive brings the app back with no key
sent, reads the focus again and lists each loss in focusLeftApp (the process and the control that held focus). On GitHub
Actions, or with -FocusDrill, it also takes the foreground away once before step 8 (focusDrill), so this recovery runs in CI.

At -ScalePercent other than 100 the display's scale is set for the run and restored afterwards. The app must report
96 x scale / 100 dpi on its launch capture (launch.png), so a run at another scale fails rather than testing the wrong size.
dpi-scale-gates.ps1 runs it at 100% and at 150% on a 1920 x 1080 display.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app under test is the installed one, activated
through the shell with its package identity. tools/msix-smoke.ps1 -Drive passes it. Without it the exe is started directly.

Usage: pwsh -File keyboard-only.ps1 -Exe <PortLens.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-ScalePercent 100]
Writes keyboard-only.json and trace.log to <Out> (on GitHub Actions: ui-capture\port-lens\keyboard-only, which the workflow
uploads) and prints the summary. Exit code 0 means every check passed.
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
  $Out = if ($env:GITHUB_ACTIONS) { Join-Path $repo 'ui-capture\port-lens\keyboard-only' } else { Join-Path ([IO.Path]::GetTempPath()) 'port-doctor-keyboard' }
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

# Focus that left the app between two presses, with the process that held it: evidence, and the input for the next key.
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
  $launchShot = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['scalePercent'] = $ScalePercent
  $summary['dpi'] = $launchShot.Dpi
  # The app must be drawn at the requested scale (96 dpi x scale / 100), or the run would test the wrong size.
  $expectedDpi = [int](96 * $ScalePercent / 100)
  if ($launchShot.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launchShot.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }
  Write-Trace 'window ready'
  $launch = Get-FoundryFocus $app
  $summary['launchFocus'] = if ($launch.InApp -and $launch.AutomationId) { "$($launch.Name) ($($launch.AutomationId))" } else { 'none' }
  if (-not ($launch.InApp -and $launch.AutomationId -eq 'Refresh')) {
    $problems.Add("at launch focus is on '$($launch.Name)' ($($launch.AutomationId)), not Refresh (the first action)")
  }

  # 1. Tab order: forward through the window, then back.
  Write-Trace 'tab order'
  $null = Reach-Stop $app 'to Settings' -Id 'SettingsButton' -MaxPresses 10
  $forward = New-Object System.Collections.Generic.List[string]
  $forward.Add((Get-StopKey (Get-FoundryFocus $app)))
  # Before a snapshot the endpoint list is empty and is not a Tab stop, so the loop has seven stops.
  for ($i = 1; $i -le 7; $i++) { Send-FoundryKey $app Tab; $forward.Add((Get-StopKey (Add-Stop "forward $i" $app))) }
  $summary['tabOrderForward'] = $forward -join ' '
  Test-Order @($forward[0..6]) @('SettingsButton', 'Filter', 'Refresh', 'Mode', 'Target', 'Port', 'Report') 'forward Tab order (before a snapshot)'
  if ($forward[7] -ne 'SettingsButton') { $problems.Add("the 7th Tab after Settings is '$($forward[7])', expected Settings again (a closed loop)") }
  $backward = New-Object System.Collections.Generic.List[string]
  for ($i = 1; $i -le 7; $i++) { Send-FoundryKey $app Tab -Shift; $backward.Add((Get-StopKey (Add-Stop "backward $i" $app))) }
  $summary['tabOrderBackward'] = $backward -join ' '
  Test-Order @($backward[0..5]) @('Report', 'Port', 'Target', 'Mode', 'Refresh', 'Filter') 'backward Tab order (before a snapshot)'
  if ($backward[6] -ne 'SettingsButton') { $problems.Add("the 7th Shift+Tab is '$($backward[6])', expected Settings (a closed loop)") }

  # 2. Enter on Refresh reads the snapshot; focus stays on Refresh and Diagnose becomes enabled.
  Write-Trace 'Refresh by Enter'
  $null = Reach-Stop $app 'to Refresh' -Id 'Refresh' -MaxPresses 4
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'Status' 'endpoints and .* in last snapshot')) { $problems.Add("after Enter on Refresh the status line says: $(Get-FoundryValue $app 'Status')") }
  $summary['statusAfterRefresh'] = Get-FoundryValue $app 'Status'
  $f = Add-Stop 'after Refresh' $app
  if ($f.AutomationId -ne 'Refresh') { $problems.Add("after Enter on Refresh, focus is on '$($f.Name)' ($($f.AutomationId)), not Refresh") }
  if (-not (Find-FoundryElement $app 'Diagnose').Current.IsEnabled) { $problems.Add('Diagnose is still disabled after the snapshot') }

  # 3. Problem type: Enter opens the list, Down moves to TCP connect, Enter chooses it.
  Write-Trace 'Problem type by keyboard'
  $null = Reach-Stop $app 'to Problem type' -Id 'Mode' -MaxPresses 2
  Send-FoundryKey $app Enter -SettleMs 400
  Send-FoundryKey $app Down -SettleMs 200
  Send-FoundryKey $app Enter -SettleMs 400
  $f = Add-Stop 'after choosing Problem type' $app
  if ($f.AutomationId -ne 'Mode') { $problems.Add("after choosing a problem type, focus is on '$($f.Name)' ($($f.AutomationId)), not Problem type") }

  # 4. Port: select its text and type 3901 (the default is 3000, so the typed value is visible).
  Write-Trace 'Port by keyboard'
  $null = Reach-Stop $app 'to Port' -Id 'Port' -MaxPresses 3
  Send-FoundryKey $app A -Ctrl -SettleMs 150
  Send-FoundryText $app '3901'
  Wait-Value $app 'Port' '3901'

  # 5. Diagnose by Tab and Enter: the report names the request, the status gives a verdict, focus stays on Diagnose.
  Write-Trace 'Diagnose by Tab and Enter'
  $null = Reach-Stop $app 'to Diagnose' -Id 'Diagnose' -MaxPresses 3
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'Report' 'Request: TCP connect 127\.0\.0\.1 port 3901')) {
    $firstLines = (@((Get-FoundryValue $app 'Report') -split '[\r\n]+') | Select-Object -First 3) -join ' / '
    $problems.Add("the report does not name the request 'TCP connect 127.0.0.1 port 3901'; its first lines are: $firstLines")
  }
  if (-not (Test-Text $app 'Status' '^Verdict: ')) { $problems.Add("after Enter on Diagnose the status line says: $(Get-FoundryValue $app 'Status')") }
  $summary['reportRequest'] = [string](@((Get-FoundryValue $app 'Report') -split '[\r\n]+') | Where-Object { $_ -like 'Request:*' } | Select-Object -First 1)
  $summary['statusAfterDiagnose'] = Get-FoundryValue $app 'Status'
  $f = Add-Stop 'after Diagnose' $app
  if (-not $f.InApp -or $f.AutomationId -ne 'Diagnose') { $problems.Add("after Enter on Diagnose, focus is on '$($f.Name)' ($($f.AutomationId); in app: $($f.InApp)), not Diagnose") }
  Save-FoundryWindowImage $app (Join-Path $Out 'after-diagnose.png') | Out-Null

  # 6. Copy report by Tab and Enter.
  Write-Trace 'Copy report by Tab and Enter'
  $null = Reach-Stop $app 'to Copy report' -Id 'CopyReport' -MaxPresses 3
  if (-not (Get-FoundryFocus $app).Enabled) { $problems.Add('Copy report is disabled after a diagnosis') }
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'Status' 'Report copied')) { $problems.Add("after Enter on Copy report the status line says: $(Get-FoundryValue $app 'Status')") }
  $f = Add-Stop 'after Copy report' $app
  if ($f.AutomationId -ne 'CopyReport') { $problems.Add("after Enter on Copy report, focus is on '$($f.Name)' ($($f.AutomationId)), not Copy report") }

  # 7. Filter: Tab to it and type; the status line counts the endpoints it shows.
  Write-Trace 'Filter by keyboard'
  $null = Reach-Stop $app 'to Filter' -Id 'Filter' -MaxPresses 8
  Send-FoundryText $app 'PID'
  Wait-Value $app 'Filter' 'PID'
  if (-not (Test-Text $app 'Status' '\d+ of \d+ endpoints')) { $problems.Add("the filter did not update the status line: $(Get-FoundryValue $app 'Status')") }
  $summary['statusAfterFilter'] = Get-FoundryValue $app 'Status'

  # Focus-loss drill (GitHub Actions, or -FocusDrill locally): the taskbar takes the foreground with focus in the Filter box, as a
  # shell pane did on windows-11-arm. Step 8 must bring the app back and reach Refresh from the focus it finds.
  if ($FocusDrill -or $env:GITHUB_ACTIONS) {
    Write-Trace 'focus-loss drill'
    $drill = Invoke-FoundryFocusDrill $app
    $summary['focusDrill'] = "tookFocus=$($drill.TookFocus): $($drill.Reason)"
    if (-not $drill.TookFocus) { $problems.Add("the focus drill did not take focus from the app, so the recovery path was not exercised ($($drill.Reason))") }
  }

  # 8. A second Refresh by Enter keeps focus on Refresh.
  Write-Trace 'second Refresh by Enter'
  $null = Reach-Stop $app 'to Refresh again' -Id 'Refresh' -MaxPresses 3
  Send-FoundryKey $app Enter -SettleMs 300
  if (-not (Test-Text $app 'Status' 'endpoints and .* in last snapshot')) { $problems.Add("after the second Enter on Refresh the status line says: $(Get-FoundryValue $app 'Status')") }
  $f = Add-Stop 'after second Refresh' $app
  if ($f.AutomationId -ne 'Refresh') { $problems.Add("after the second Enter on Refresh, focus is on '$($f.Name)' ($($f.AutomationId)), not Refresh") }

  # 9. Settings flyout: Enter opens it, Tab reaches the usage switch or the privacy link, Escape returns focus to Settings.
  Write-Trace 'Settings flyout'
  $null = Reach-Stop $app 'to Settings' -Id 'SettingsButton' -MaxPresses 14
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

  # 10. Names: every interactive control in the window, and every focus stop the drive reached.
  Write-Trace 'names'
  $issues = @(Get-FoundryAccessibilityIssues $app)
  $summary['accessibilityIssues'] = @($issues | ForEach-Object { "$($_.Issue) $($_.Type) $($_.AutomationId)" })
  if ($issues.Count -gt 0) {
    $named = @($issues | ForEach-Object { "$($_.Type) $($_.AutomationId)" }) -join ', '
    $problems.Add("$($issues.Count) interactive control(s) have no accessible name: $named")
  }
  # The endpoint list has the control type List, which the check above does not read, so its name is checked here.
  $endpointList = Find-FoundryElement $app 'Rows'
  $summary['endpointListName'] = $endpointList.Current.Name
  if (-not "$($endpointList.Current.Name)".Trim()) { $problems.Add('the endpoint list (Rows) has no accessible name') }
  $unnamed = @($stops.ToArray() | Where-Object { $_.inApp -and -not "$($_.name)".Trim() } | ForEach-Object { if ($_.id) { $_.id } else { "at step '$($_.step)'" } } | Select-Object -Unique)
  foreach ($label in $unnamed) { $problems.Add("focus stop $label has no accessible name") }

  # 11. The app's own close.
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
Write-Host "Port Doctor keyboard-only drive: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems.ToArray()) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
