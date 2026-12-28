<#
Command Doctor at its default window size and a DPI scale (layout gate; ROADMAP, Platform: "At the default window size,
fields are cut off or hidden ... Seen at 150%"). This drive measures that with real UI Automation geometry. It launches the
published exe without resizing it, so the window opens at the size the app sets, and it presses no keys.

At -ScalePercent (default 100; the display is changed only for other values, and restored afterwards) it checks that:
  - the app reports 96 x scale / 100 dpi on its launch capture (launch.png), so the scale is really in effect;
  - Settings, the command box, Shell, Working folder, Diagnose, Copy report, the PATH review header and the status line
    are fully inside the window, so no control is cut off by its edge;
  - the Diagnosis box shows at least 100 DIPs of its height inside the window (a few lines of a report).
The window is measured by its DWM extended frame (the visible window, without the invisible resize border). DIPs are
physical pixels divided by the scale. The drive writes default-window.json, with every measured rectangle in DIPs, and
launch.png. Exit code 0 means every check passed.

Usage: pwsh -File default-window.ps1 -Exe <PathLens.App.exe> [-Out <folder>] [-ScalePercent 100]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\path-lens\default-window' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-default-window' }),
  [ValidateRange(100, 300)][int]$ScalePercent = 100
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$f = $ScalePercent / 100.0   # physical pixels per DIP
$problems = [Collections.Generic.List[string]]::new()
$summary = [ordered]@{ exe = $Exe; scalePercent = $ScalePercent }
$controls = [ordered]@{}

function ConvertTo-Dip([double]$Pixels) { [math]::Round($Pixels / $f, 1) }

function Format-Box($Box) {
  if ($Box.Empty) { return 'no bounds' }
  "left $(ConvertTo-Dip $Box.Left), top $(ConvertTo-Dip $Box.Top), right $(ConvertTo-Dip $Box.Right), bottom $(ConvertTo-Dip $Box.Bottom) DIP"
}

function Get-VisibleHeight($Box, $Window) {
  # The part of the box's height inside the window, in physical pixels.
  if ($Box.Empty) { return 0 }
  return [math]::Max(0, [math]::Min($Box.Bottom, $Window.Bottom) - [math]::Max($Box.Top, $Window.Top))
}

function Find-ByName($App, [string]$Pattern) {
  # The collapsed PATH review header has no AutomationId, so it is found by its visible name.
  $all = $App.Window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
  foreach ($e in $all) {
    if ($e.Current.Name -match $Pattern -and -not $e.Current.BoundingRectangle.IsEmpty) { return $e }
  }
  throw "Element not found by name: $Pattern"
}

$app = $null
$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  $app = Start-FoundryApp -Exe $Exe
  Assert-FoundryForeground -App $app
  Start-Sleep -Milliseconds 800   # the first layout pass
  $launch = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['dpi'] = $launch.Dpi
  $expectedDpi = [int](96 * $ScalePercent / 100)
  if ($launch.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launch.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }

  $window = Get-FoundryWindowFrame -App $app
  $summary['windowDip'] = "$(ConvertTo-Dip ($window.Right - $window.Left)) x $(ConvertTo-Dip ($window.Bottom - $window.Top))"
  $controls['window'] = Format-Box $window
  $boxes = [ordered]@{}
  foreach ($id in 'SettingsButton', 'Command', 'ShellChoice', 'WorkingFolder', 'Diagnose', 'CopyReport', 'Status') {
    $boxes[$id] = Get-FoundryElementBox (Find-FoundryElement $app $id)
  }
  $boxes['PATH review header'] = Get-FoundryElementBox (Find-ByName $app '^PATH review')
  foreach ($id in @($boxes.Keys)) {
    $controls[$id] = Format-Box $boxes[$id]
    if (-not (Test-FoundryBoxInside $boxes[$id] $window)) { $problems.Add("$id is not fully inside the window: $($controls[$id])") }
  }
  $diagnosis = Get-FoundryElementBox (Find-FoundryElement $app 'CommandReport')
  $controls['CommandReport (Diagnosis)'] = Format-Box $diagnosis
  $diagnosisHeight = Get-VisibleHeight $diagnosis $window
  $summary['diagnosisVisibleDip'] = ConvertTo-Dip $diagnosisHeight
  if ($diagnosisHeight -lt (100 * $f)) { $problems.Add("the Diagnosis box shows $(ConvertTo-Dip $diagnosisHeight) DIP of its height inside the window (at least 100)") }
} catch {
  $problems.Add("drive error: $($_.Exception.Message)")
} finally {
  if ($app) { Stop-FoundryApp -App $app }
  if ($null -ne $previousScale) {
    try { Set-FoundryDpiScale -Percent $previousScale | Out-Null } catch { $problems.Add("restoring the display scale failed: $($_.Exception.Message)") }
  }
}

$summary['controls'] = $controls
$summary['problems'] = $problems.ToArray()
$summary['result'] = if ($problems.Count -eq 0) { 'passed' } else { 'failed' }
$json = $summary | ConvertTo-Json -Depth 6
Set-Content -LiteralPath (Join-Path $Out 'default-window.json') -Value $json -Encoding utf8
Write-Host $json
Write-Host "Command Doctor default window at $ScalePercent%: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
