<#
Keyboard-only check of the core task for Marketplace Delivery Converter (accessibility gate: keyboard and accessible names).

Drives the published exe with real key presses only (SendInput: Tab, Shift+Tab, Enter, Escape and typed text). UI Automation
reads which element has keyboard focus, the status line and the results, and lists controls without an accessible name. No
pattern is invoked to change the app. The window is closed with the app's own close, not a key press. Steps:
  0. At launch focus must be inside the app, on a named control.
  1. Tab forward through the window and then Shift+Tab back. The order must be a closed loop: Settings, Source folder, Separate
     output parent folder, Contract name, Canvas, Width, Height, Minimum longest side, Maximum size, Background, Output name,
     Contract file, Load contract, Save contract, Convert batch, Results, and back to Settings.
  2. Tab to Source folder and type the path of a sandbox folder with 120 synthetic photos; Tab to Separate output parent folder
     and type the path of an empty folder beside it. Each field must hold the typed text.
  3. Focus-loss drill (on GitHub Actions, or with -FocusDrill): the taskbar takes the foreground once. The drive brings the app
     back with no key sent and continues from the focus it finds.
  4. Enter on Convert batch starts the batch. Focus must stay on Convert batch while the batch runs and after it ends; the status
     line must report 120 passed and 0 failed; the new output folder must hold 120 JPEG files and delivery-manifest.csv.
  5. Enter on Convert batch again, Tab to Cancel while the batch runs and press Enter on it. The status line must say the batch
     was cancelled, and focus must return to Convert batch instead of being lost.
  6. Tab to Settings and press Enter: focus must enter the Settings flyout, on the usage switch or, when the switch does not take
     focus (a build without telemetry values), on the privacy link. Escape must return focus to Settings.
  7. Every interactive control in the window must have an accessible name (Get-FoundryAccessibilityIssues), and every focus stop
     the drive reached must be named.
  8. Close the window with the app's own close and check that the process exits.
Focus that another process takes between two presses is not counted as a press: the drive brings the app back with no key sent,
reads the focus again and lists each loss in focusLeftApp (the process and the control that held focus).

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app under test is the installed one, activated
through the shell with its package identity. Without it the exe is started directly.

Usage: pwsh -File keyboard-only.ps1 -Exe <BatchConverter.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-FocusDrill]
Writes keyboard-only.json, trace.log and PNG captures to <Out> (on GitHub Actions: ui-capture\batch-converter\keyboard-only, which
the workflow uploads) and prints the summary. Exit code 0 means every check passed.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = '',
  [string]$AppUserModelId = '',
  [switch]$FocusDrill
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\StoreShots.psm1') -Force
if (-not $Out) {
  $Out = if ($env:GITHUB_ACTIONS) { Join-Path $repo 'ui-capture\batch-converter\keyboard-only' } else { Join-Path ([IO.Path]::GetTempPath()) 'batch-converter-keyboard' }
}
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path

$problems = New-Object System.Collections.Generic.List[string]
$stops = New-Object System.Collections.Generic.List[object]
$focusLeft = New-Object System.Collections.Generic.List[object]
$summary = [ordered]@{ exe = $Exe; appUserModelId = $AppUserModelId }
$photoCount = 120
$expectedForward = @('SettingsButton', 'Source', 'Destination', 'ContractName', 'CanvasMode', 'Width', 'Height', 'MinSide', 'Kilobytes', 'Background', 'NamePattern', 'ContractPath', 'LoadContract', 'SaveContract', 'Run', 'Output')
$expectedBackward = @($expectedForward[($expectedForward.Count - 1)..0])
$sandbox = $null
$app = $null

function Write-Trace([string]$Message) {
  Add-Content -LiteralPath (Join-Path $Out 'trace.log') -Value ('{0:HH:mm:ss.fff} {1}' -f (Get-Date), $Message)
}

# A focus stop as a short key: its AutomationId, or its name when the control has none.
function Get-StopKey($Focus) {
  if ($Focus.AutomationId) { return [string]$Focus.AutomationId }
  return "name:$($Focus.Name)"
}

function Add-Stop([string]$Step, $App) {
  $f = Get-AppFocus $App $Step
  $stops.Add([pscustomobject]@{ step = $Step; id = $f.AutomationId; name = $f.Name; type = $f.Type; enabled = $f.Enabled; inApp = $f.InApp })
  return $f
}

function Test-Wanted($Focus, [string]$Id) {
  return ($Focus.InApp -and $Focus.AutomationId -eq $Id)
}

# The focus now, for a step. When another process holds it, the drive brings the app back with no key sent, lists the loss
# in focusLeftApp and reads the focus again. A window that opened between two presses took focus in two installed ARM64
# gates on 2026-12-31 (msix-package run 52973672751, wsl.exe): the Tab order and the batch check failed on it. Focus inside
# the app is returned unchanged, so a focus move by the app is still a failure.
function Get-AppFocus($App, [string]$Step) {
  $f = Get-FoundryFocus $App
  if ($f.InApp) { return $f }
  $focusLeft.Add([pscustomobject]@{ step = $Step; process = $f.ProcessName; type = $f.Type; name = $f.Name })
  Write-Trace "focus left the app at '$Step': $($f.ProcessName) $($f.Type) '$($f.Name)'"
  return (Restore-FoundryFocus $App)
}

# Presses Tab until focus is on the wanted control (an AutomationId). Throws when it is not reached.
function Reach-Stop($App, [string]$Step, [string]$Id, [int]$MaxPresses = 12) {
  for ($i = 0; $i -le $MaxPresses; $i++) {
    $f = Get-FoundryFocus $App
    if (-not $f.InApp) {
      # Another process holds focus (on windows-11-arm a shell pane took it between two Tabs). Bring the app back and continue
      # from the focus it reports: a Tab counted from the press count could skip a stop.
      $focusLeft.Add([pscustomobject]@{ step = "$Step, press $i"; process = $f.ProcessName; type = $f.Type; name = $f.Name })
      Write-Trace "focus left the app at '$Step, press $i': $($f.ProcessName) $($f.Type) '$($f.Name)'"
      $f = Restore-FoundryFocus $App
      if (-not $f.InApp) { throw "${Step}: focus stayed in $($f.ProcessName) ($($f.Type) '$($f.Name)') after the app was brought back" }
    }
    if (Test-Wanted $f $Id) { return $f }
    if ($i -lt $MaxPresses) { Send-FoundryKey $App Tab; $null = Add-Stop "$Step, press $($i + 1)" $App }
  }
  throw "${Step}: Tab did not reach $Id within $MaxPresses presses; focus is on '$($f.Name)' ($($f.AutomationId))"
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
  # Focus inside the flyout: the usage switch when it takes focus, otherwise the privacy link.
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $f = Get-AppFocus $App 'waiting for the Settings flyout'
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

try {
  # The photos and the output parent live in a sandbox folder of this run, outside the app's own folders.
  $sandbox = Join-Path ([IO.Path]::GetTempPath()) ('bc-keyboard-' + [guid]::NewGuid().ToString('N'))
  $source = Join-Path $sandbox 'Product photos'
  $parent = Join-Path $sandbox 'For marketplace'
  New-Item -ItemType Directory -Force -Path $source, $parent | Out-Null
  for ($i = 1; $i -le $photoCount; $i++) {
    $color = '#{0:X6}' -f (($i * 2654435761) -band 0xFFFFFF)
    New-SampleImage (Join-Path $source ('product-{0:000}.jpg' -f $i)) -Color $color -Width 1600 -Height 1200
  }
  Write-Trace "sandbox ready: $photoCount photos"

  $app = Start-FoundryApp -Exe $Exe -AppUserModelId $AppUserModelId
  Maximize-FoundryWindow -App $app
  Assert-FoundryForeground -App $app
  Start-Sleep -Milliseconds 500
  $launchShot = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['dpi'] = $launchShot.Dpi
  Write-Trace 'window ready'
  $launch = Get-FoundryFocus $app
  $summary['launchFocus'] = if ($launch.InApp -and $launch.Name) { "$($launch.Name) ($($launch.AutomationId))" } else { 'none' }
  if (-not ($launch.InApp -and $launch.Name)) {
    $problems.Add("at launch focus is on '$($launch.Name)' ($($launch.AutomationId); in app: $($launch.InApp)), not on a named control in the app")
  }

  # 1. Tab order: forward through the window, then back.
  Write-Trace 'tab order'
  $null = Reach-Stop $app 'to Settings' 'SettingsButton' 17
  $forward = New-Object System.Collections.Generic.List[string]
  $forward.Add((Get-StopKey (Get-FoundryFocus $app)))
  for ($i = 1; $i -le 16; $i++) { Send-FoundryKey $app Tab; $forward.Add((Get-StopKey (Add-Stop "forward $i" $app))) }
  $summary['tabOrderForward'] = $forward -join ' '
  Test-Order @($forward[0..15]) $expectedForward 'forward Tab order'
  if ($forward[16] -ne 'SettingsButton') { $problems.Add("the 16th Tab after Settings is '$($forward[16])', expected Settings again (a closed loop)") }
  $backward = New-Object System.Collections.Generic.List[string]
  for ($i = 1; $i -le 16; $i++) { Send-FoundryKey $app Tab -Shift; $backward.Add((Get-StopKey (Add-Stop "backward $i" $app))) }
  $summary['tabOrderBackward'] = $backward -join ' '
  Test-Order @($backward[0..15]) $expectedBackward 'backward Tab order'

  # 2. The two folder fields: Tab to each, type the path, and check that the field holds it.
  Write-Trace 'fields by keyboard'
  $null = Reach-Stop $app 'to Source folder' 'Source' 3
  Send-FoundryText $app $source
  Wait-Value $app 'Source' $source
  $null = Reach-Stop $app 'to Separate output parent folder' 'Destination' 2
  Send-FoundryText $app $parent
  Wait-Value $app 'Destination' $parent

  # 3. Focus-loss drill on GitHub Actions or with -FocusDrill: another program takes the foreground, and the app takes it back.
  if ($FocusDrill -or $env:GITHUB_ACTIONS) {
    Write-Trace 'focus-loss drill'
    $drill = Invoke-FoundryFocusDrill $app
    $summary['focusDrill'] = "tookFocus=$($drill.TookFocus): $($drill.Reason)"
    if (-not $drill.TookFocus) { $problems.Add("the focus drill did not take focus from the app, so the recovery path was not exercised ($($drill.Reason))") }
    $back = Restore-FoundryFocus $app
    $summary['focusAfterDrill'] = "$($back.Name) ($($back.AutomationId); in app: $($back.InApp))"
    if (-not $back.InApp) { $problems.Add("after the focus drill, focus stayed in $($back.ProcessName) ($($back.Type) '$($back.Name)')") }
  }

  # 4. Enter on Convert batch starts the batch. Focus must stay on it while the batch runs and after it ends.
  Write-Trace 'batch by Enter'
  $null = Reach-Stop $app 'to Convert batch' 'Run' 16
  Send-FoundryKey $app Enter -SettleMs 150
  $afterEnter = Add-Stop 'after Enter on Convert batch' $app
  if (-not (Test-Wanted $afterEnter 'Run')) {
    $problems.Add("Enter on Convert batch left focus on '$($afterEnter.Name)' ($($afterEnter.AutomationId); in app: $($afterEnter.InApp)) while the batch starts, not on Convert batch")
  }
  $duringLoss = $null
  $status = ''
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    Start-Sleep -Milliseconds 250
    $f = Get-AppFocus $app 'while the batch runs'
    if (-not (Test-Wanted $f 'Run') -and -not $duringLoss) { $duringLoss = "'$($f.Name)' ($($f.AutomationId); in app: $($f.InApp))" }
    $status = [string](Get-FoundryValue $app 'Status')
  } while (-not ($status -match '^\d+ passed, \d+ failed') -and $clock.Elapsed.TotalSeconds -lt 180)
  $summary['batchStatus'] = $status
  if ($duringLoss) { $problems.Add("focus left Convert batch while the batch ran: it is on $duringLoss") }
  if ($status -notmatch '^120 passed, 0 failed') { $problems.Add("the batch did not report 120 passed and 0 failed; the status line says '$status'") }
  Start-Sleep -Milliseconds 300
  $afterBatch = Add-Stop 'after the batch' $app
  if (-not (Test-Wanted $afterBatch 'Run')) {
    $problems.Add("after the batch, focus is on '$($afterBatch.Name)' ($($afterBatch.AutomationId); in app: $($afterBatch.InApp)), not on Convert batch")
  }
  $null = Save-FoundryWindowImage $app (Join-Path $Out 'after-batch.png')
  $results = Get-ChildItem -LiteralPath $parent -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  $jpegs = 0
  $manifest = $false
  if ($results) {
    $jpegs = @(Get-ChildItem -LiteralPath $results.FullName -Filter '*.jpg').Count
    $manifest = Test-Path -LiteralPath (Join-Path $results.FullName 'delivery-manifest.csv')
  }
  $summary['outputJpegs'] = $jpegs
  $summary['manifestWritten'] = $manifest
  if ($jpegs -ne $photoCount) { $problems.Add("the output folder holds $jpegs JPEG files, not $photoCount") }
  if (-not $manifest) { $problems.Add('the output folder has no delivery-manifest.csv') }

  # 5. A second batch, cancelled from the keyboard: Tab from Convert batch reaches Cancel while the batch runs.
  Write-Trace 'batch again, cancelled by keyboard'
  try {
    $null = Reach-Stop $app 'back to Convert batch' 'Run' 3
    Send-FoundryKey $app Enter -SettleMs 100
    Send-FoundryKey $app Tab -SettleMs 150
    $during = Get-AppFocus $app 'Tab during the batch'
    $summary['focusAfterTabDuringBatch'] = "$($during.Name) ($($during.AutomationId))"
    if (-not (Test-Wanted $during 'Cancel')) {
      throw "Tab while the batch runs did not reach Cancel: focus is on '$($during.Name)' ($($during.AutomationId)); the batch may have ended first"
    }
    $null = Add-Stop 'Cancel during the batch' $app
    Send-FoundryKey $app Enter -SettleMs 300
    if (-not (Test-Text $app 'Status' '^Cancelled' 60000)) {
      $problems.Add("Enter on Cancel did not cancel the batch: the status line says '$(Get-FoundryValue $app 'Status')'")
    }
    $summary['statusAfterCancel'] = [string](Get-FoundryValue $app 'Status')
    Start-Sleep -Milliseconds 300
    $afterCancel = Add-Stop 'after Cancel' $app
    if (-not (Test-Wanted $afterCancel 'Run')) {
      $problems.Add("after Enter on Cancel, focus is on '$($afterCancel.Name)' ($($afterCancel.AutomationId); in app: $($afterCancel.InApp)), not on Convert batch")
    }
    $null = Save-FoundryWindowImage $app (Join-Path $Out 'after-cancel.png')
  } catch {
    $problems.Add("cancel by keyboard: $($_.Exception.Message)")
  }

  # 6. Settings flyout: Enter opens it, Tab reaches the usage switch or the privacy link, Escape returns focus to Settings.
  Write-Trace 'Settings flyout'
  try {
    $null = Reach-Stop $app 'to Settings' 'SettingsButton' 4
    Send-FoundryKey $app Enter -SettleMs 300
    $first = Wait-FlyoutFocus $app
    $null = Add-Stop 'Settings opened' $app
    if ($first.AutomationId -eq 'ShareUsageToggle') {
      Send-FoundryKey $app Tab
      $link = Add-Stop 'flyout after Tab' $app
      if ($link.Name -ne 'Privacy policy') { $problems.Add("Tab in the flyout reached '$($link.Name)' ($($link.AutomationId)), not the privacy link") }
      $summary['flyoutFirstStop'] = 'usage switch'
    } elseif ($first.Name -eq 'Privacy policy') {
      $summary['flyoutFirstStop'] = 'privacy link (the usage switch did not take focus)'
    } else {
      $summary['flyoutFirstStop'] = "other: $($first.Name) ($($first.AutomationId))"
      $problems.Add("Enter on Settings put focus on '$($first.Name)' ($($first.AutomationId)), not the usage switch or the privacy link")
    }
    Send-FoundryKey $app Escape -SettleMs 300
    $back = Wait-Focus $app 'SettingsButton' 3000
    $null = Add-Stop 'Settings closed' $app
    if ($back.AutomationId -ne 'SettingsButton') { $problems.Add("Escape left focus on '$($back.Name)' ($($back.AutomationId)), not Settings") }
  } catch {
    $problems.Add("Settings flyout: $($_.Exception.Message)")
  }

  # 7. Names: every interactive control in the window, and every focus stop the drive reached.
  Write-Trace 'names'
  $issues = @(Get-FoundryAccessibilityIssues $app)
  $summary['accessibilityIssues'] = @($issues | ForEach-Object { "$($_.Issue) $($_.Type) $($_.AutomationId)" })
  if ($issues.Count -gt 0) {
    $named = @($issues | ForEach-Object { "$($_.Type) $($_.AutomationId)" }) -join ', '
    $problems.Add("$($issues.Count) interactive control(s) have no accessible name: $named")
  }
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
  if ($sandbox -and (Test-Path -LiteralPath $sandbox)) { Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue }
}

$summary['focusLeftApp'] = $focusLeft.ToArray()
$summary['stops'] = $stops.ToArray()
$summary['problems'] = $problems.ToArray()
$summary['result'] = if ($problems.Count -eq 0) { 'passed' } else { 'failed' }
Write-Trace "summary: $($summary['result'])"
$json = $summary | ConvertTo-Json -Depth 6
Set-Content -LiteralPath (Join-Path $Out 'keyboard-only.json') -Value $json -Encoding utf8
Write-Host $json
Write-Host "Batch Converter keyboard-only drive: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems.ToArray()) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
