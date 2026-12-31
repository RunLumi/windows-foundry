<#
Keyboard-only check of the core task for Document Change Evidence (accessibility gate: keyboard and accessible names).

Drives the published exe with real key presses only (SendInput: Tab, Shift+Tab, Enter, Escape and typed text). UI
Automation is used to read which element has keyboard focus, the result and the status line, and to list controls
without an accessible name; no pattern is invoked to change the app. The window is closed with the app's own close,
not a key press (the shared key map has no Alt+F4). Steps:
  0. At launch focus must be on Previous version, the first field.
  1. Tab forward from Previous version through every stop, then Shift+Tab back. The order must be a closed loop:
     forward After, Compare clauses, Results, Settings, Previous version; backward Settings, Results, Compare clauses,
     After, Previous version.
  2. Type the previous version, Tab to New version and type the new version. Each box must hold what was typed.
  3. Tab to Compare clauses and press Enter. The report must count at least one material change and name both words
     that changed (Ruritania and Freedonia). The status line must report the result. Focus must stay in the app.
  4. Tab to Results (read-only). Focus must be on it.
  5. Tab to Settings and press Enter: focus must enter the flyout on the usage switch, or on the privacy link when the switch is disabled (a build without telemetry values); from the switch, Tab must reach the privacy link,
     and Escape must close the flyout and return focus to Settings. The switch and the link are never activated.
  6. Every focus stop must be inside the app and named, and no interactive control in the window may lack a name
     (Get-FoundryAccessibilityIssues).
  7. Close the window with the app's own close and check that the process exits.

-ScalePercent (150% gate) sets the display's DPI scale for the run and restores it. The app must report 96 x scale / 100
dpi on its launch capture (launch.png), so a run on a display at another scale fails rather than testing the wrong size.
dpi-scale-gates.ps1 runs it at 150% on a 1920 x 1080 display.

Focus that another process takes is not the app's fault: the drive brings the app back with no key sent to it, reads the focus
again and lists the loss in focusLeftApp. Focus that no process holds is still a problem, and so is focus on the wrong control.
On GitHub Actions a drill makes the taskbar take the foreground once, so the recovery itself is checked in every run.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the installed app is activated through the shell
with its package identity. tools/msix-smoke.ps1 -Drive passes it. Without it the exe is started directly.

Usage: powershell -File keyboard-only.ps1 -Exe <LocalAiWorkbench.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-ScalePercent 100]
Writes keyboard-only.json and trace.log to <Out> (on GitHub Actions: ui-capture\local-ai-workbench\keyboard-only, which the
workflow uploads) and prints the summary. Exit code 0 means every check passed.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = '',
  [string]$AppUserModelId = '',
  [ValidateRange(100, 300)][int]$ScalePercent = 100
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
if (-not $Out) {
  $Out = if ($env:GITHUB_ACTIONS) { Join-Path $repo 'ui-capture\local-ai-workbench\keyboard-only' } else { Join-Path ([IO.Path]::GetTempPath()) 'document-change-keyboard' }
}
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path

$previous = @'
1. Services. The Provider shall deliver the Services described in Schedule A.
2. Fees. The Client shall pay each invoice within 30 days.
3. Governing law. This agreement is governed by the laws of Ruritania.
'@
$revised = @'
1. Services. The Provider may deliver the Services described in Schedule A.
2. Fees. The Client shall pay each invoice within 30 days.
3. Governing law. This agreement is governed by the laws of Freedonia.
'@

$problems = New-Object System.Collections.Generic.List[string]
$stops = New-Object System.Collections.Generic.List[object]
$focusLeft = New-Object System.Collections.Generic.List[object]
$summary = [ordered]@{ exe = $Exe; appUserModelId = $AppUserModelId; arch = $env:PROCESSOR_ARCHITECTURE }

function Write-Trace([string]$Message) {
  Add-Content -LiteralPath (Join-Path $Out 'trace.log') -Value ('{0:HH:mm:ss.fff} {1}' -f (Get-Date), $Message)
}

function Get-Normalized([string]$Text) {
  return (($Text -replace "`r`n", "`n") -replace "`r", "`n")
}

# The focus now, for a step. When another process holds it, the loss is recorded, the app is brought back and the focus is read
# again. When no process holds it, the reading is returned as it is, so an app that drops focus still fails.
function Get-AppFocus($App, [string]$Step) {
  $f = Get-FoundryFocus $App
  if ($f.InApp -or -not $f.ProcessName) { return $f }
  $focusLeft.Add([pscustomobject]@{ step = $Step; process = $f.ProcessName; type = $f.Type; name = $f.Name })
  Write-Trace "focus left the app at '$Step': $($f.ProcessName) $($f.Type) '$($f.Name)'"
  return (Restore-FoundryFocus $App)
}

function Add-Stop([string]$Step, $App) {
  $f = Get-AppFocus $App $Step
  $stops.Add([pscustomobject]@{ step = $Step; id = $f.AutomationId; name = $f.Name; type = $f.Type; enabled = $f.Enabled; inApp = $f.InApp })
  return $f
}

function Test-Stop($App, [string]$Step, [string]$Id, [string]$Name = '') {
  $f = Add-Stop $Step $App
  if ($f.AutomationId -ne $Id) { $problems.Add("${Step}: focus is on '$($f.Name)' ($($f.AutomationId)), expected $Id") }
  elseif ($Name -and $f.Name -ne $Name) { $problems.Add("${Step}: $Id is named '$($f.Name)', expected '$Name'") }
  return $f
}

function Wait-Focus($App, [string]$Id, [int]$TimeoutMs = 3000) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $f = Get-AppFocus $App "waiting for $Id"
    if ($f.AutomationId -eq $Id) { return $f }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $f
}

function Wait-FlyoutFocus($App, [int]$TimeoutMs = 3000) {
  # Focus inside the flyout: the usage switch when it is enabled, otherwise the privacy link.
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $f = Get-AppFocus $App 'waiting for the Settings flyout'
    if ($f.AutomationId -eq 'ShareUsageToggle' -or $f.Name -eq 'Privacy policy') { return $f }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $f
}

function Send-Lines($App, [string]$Text) {
  $lines = @($Text -split '\r?\n')
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($i -gt 0) { Send-FoundryKey $App Enter -SettleMs 50 }
    if ($lines[$i].Length -gt 0) { Send-FoundryText $App $lines[$i] -SettleMs 50 }
  }
}

function Wait-Value($App, [string]$Id, [string]$Expected) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $actual = Get-Normalized (Get-FoundryValue $App $Id)
    if ($actual -eq $Expected) { return }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt 15000)
  $problems.Add("$Id does not hold the typed text: it holds $($actual.Length) characters, expected $($Expected.Length)")
}

$app = $null
$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  $app = Start-FoundryApp -Exe $Exe -AppUserModelId $AppUserModelId
  Maximize-FoundryWindow -App $app
  Assert-FoundryForeground -App $app
  Start-Sleep -Milliseconds 500
  Write-Trace 'window ready'
  # The app must be drawn at the requested scale (96 dpi x scale / 100); the launch capture is kept as evidence.
  $launch = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['scalePercent'] = $ScalePercent
  $summary['dpi'] = $launch.Dpi
  $expectedDpi = [int](96 * $ScalePercent / 100)
  if ($launch.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launch.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }

  # 0. Launch focus.
  $launch = Add-Stop 'launch' $app
  $summary['launchFocus'] = "$($launch.Name) ($($launch.AutomationId))"
  if ($launch.AutomationId -ne 'Before') { $problems.Add("at launch focus is on '$($launch.Name)' ($($launch.AutomationId)), not Previous version") }
  for ($i = 0; $i -lt 8 -and (Get-AppFocus $app 'to Previous version').AutomationId -ne 'Before'; $i++) { Send-FoundryKey $app Tab }
  if ((Get-AppFocus $app 'to Previous version').AutomationId -ne 'Before') { throw 'Tab did not reach Previous version within 8 presses.' }

  # 1. Tab order, forward and back, as a closed loop.
  Write-Trace 'tab order'
  $forward = @()
  for ($i = 1; $i -le 5; $i++) { Send-FoundryKey $app Tab; $forward += (Add-Stop "forward $i" $app).AutomationId }
  $summary['tabOrderForward'] = $forward -join ' '
  if ($summary['tabOrderForward'] -ne 'After Run Output SettingsButton Before') { $problems.Add("forward Tab order is '$($summary['tabOrderForward'])', expected 'After Run Output SettingsButton Before'") }
  $backward = @()
  for ($i = 1; $i -le 5; $i++) { Send-FoundryKey $app Tab -Shift; $backward += (Add-Stop "backward $i" $app).AutomationId }
  $summary['tabOrderBackward'] = $backward -join ' '
  if ($summary['tabOrderBackward'] -ne 'SettingsButton Output Run After Before') { $problems.Add("backward Tab order is '$($summary['tabOrderBackward'])', expected 'SettingsButton Output Run After Before'") }

  # Focus-loss drill: the taskbar takes the foreground once, and the drive must get the same field back.
  if ($env:GITHUB_ACTIONS) {
    $drill = Invoke-FoundryFocusDrill $app
    $afterDrill = Get-AppFocus $app 'focus-loss drill'
    $summary['focusDrill'] = [ordered]@{ tookFocus = $drill.TookFocus; reason = $drill.Reason; focusAfter = $afterDrill.AutomationId }
    if (-not $drill.TookFocus) { $problems.Add("the focus-loss drill did not take focus: $($drill.Reason)") }
    if ($afterDrill.AutomationId -ne 'Before') { $problems.Add("after the focus-loss drill focus is on '$($afterDrill.Name)' ($($afterDrill.AutomationId)), not Previous version") }
  }

  # 2. Type both versions by keyboard.
  Write-Trace 'typing'
  $null = Test-Stop $app 'typing start' 'Before'
  Send-Lines $app $previous
  Wait-Value $app 'Before' (Get-Normalized $previous)
  Send-FoundryKey $app Tab
  $null = Test-Stop $app 'to New version' 'After'
  Send-Lines $app $revised
  Wait-Value $app 'After' (Get-Normalized $revised)

  # 3. Compare clauses with Enter.
  Write-Trace 'compare'
  Send-FoundryKey $app Tab
  $null = Test-Stop $app 'to Compare clauses' 'Run' 'Compare clauses'
  Save-FoundryWindowImage $app (Join-Path $Out 'focus-on-compare.png') | Out-Null
  Send-FoundryKey $app Enter
  $material = 0
  $namesNewWords = $false
  try {
    $report = Wait-FoundryText -App $app -Id 'Output' -Pattern '^Material changes: \d+\.'
    $material = [int]([regex]::Match($report, '^Material changes: (\d+)\.').Groups[1].Value)
    $namesNewWords = ($report -match 'Ruritania') -and ($report -match 'Freedonia')
  } catch { $problems.Add("no comparison report appeared: $($_.Exception.Message)") }
  $summary['materialChanges'] = $material
  $summary['reportNamesNewWords'] = $namesNewWords
  if ($material -lt 1 -or -not $namesNewWords) { $problems.Add('the comparison did not report the changed words') }
  try { Wait-FoundryText -App $app -Id 'Status' -Pattern 'material changes' | Out-Null } catch { $problems.Add('the status line does not report the result') }
  $afterRun = Add-Stop 'after Compare clauses' $app
  if (-not $afterRun.InApp) { $problems.Add('focus left the app after Compare clauses') }

  # 4. Results (read-only text) is reachable by Tab.
  Send-FoundryKey $app Tab
  $null = Test-Stop $app 'to Results' 'Output'

  # 5. Settings flyout: opens on Enter, Tab reaches the privacy link, Escape returns focus to Settings.
  Write-Trace 'settings'
  Send-FoundryKey $app Tab
  $null = Test-Stop $app 'to Settings' 'SettingsButton' 'Settings'
  if ((Get-AppFocus $app 'before Settings').AutomationId -eq 'SettingsButton') {
    Send-FoundryKey $app Enter -SettleMs 300
    $first = Wait-FlyoutFocus $app
    $null = Add-Stop 'Settings opened' $app
    if ($first.AutomationId -eq 'ShareUsageToggle') {
      Send-FoundryKey $app Tab
      $link = Add-Stop 'flyout after Tab' $app
      if ($link.Name -ne 'Privacy policy') { $problems.Add("Tab in the flyout reached '$($link.Name)' ($($link.AutomationId)), not the privacy link") }
    } elseif ($first.Name -ne 'Privacy policy') {
      $problems.Add("Enter on Settings put focus on '$($first.Name)' ($($first.AutomationId)), not the usage switch or the privacy link")
    }
    $summary['flyoutFirstStop'] = if ($first.AutomationId -eq 'ShareUsageToggle') { 'usage switch' } elseif ($first.Name -eq 'Privacy policy') { 'privacy link (the switch is disabled or skipped)' } else { "other: $($first.Name)" }
    Send-FoundryKey $app Escape -SettleMs 300
    $back = Wait-Focus $app 'SettingsButton' 3000
    $null = Add-Stop 'Settings closed' $app
    if ($back.AutomationId -ne 'SettingsButton') { $problems.Add("Escape left focus on '$($back.Name)' ($($back.AutomationId)), not Settings") }
  } else {
    $problems.Add('the flyout steps were skipped: focus was not on Settings, so no key was sent')
  }

  # 6. Names: every control in the window, and every focus stop the drive reached.
  Write-Trace 'names'
  $issues = @(Get-FoundryAccessibilityIssues $app)
  $summary['accessibilityIssues'] = @($issues | ForEach-Object { "$($_.Issue) $($_.Type) $($_.AutomationId)" })
  if ($issues.Count -gt 0) { $problems.Add("$($issues.Count) interactive control(s) have no accessible name") }
  $unnamed = @($stops.ToArray() | Where-Object { $_.inApp -and -not $_.name.Trim() } | ForEach-Object { $_.id } | Select-Object -Unique)
  foreach ($id in $unnamed) { $problems.Add("focus stop '$id' has no accessible name") }

  # 7. The app's own close.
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
Write-Host "Document Change Evidence keyboard-only drive: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems.ToArray()) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
