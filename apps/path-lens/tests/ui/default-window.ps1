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

With -ExpandReview the drive also opens the PATH review (the expander under the status fields), as a user does. It checks, as
the review opens and again after Refresh (which only reads PATH), that Settings, the command box, Shell, Working folder,
Diagnose, Copy report, the PATH review header and the status line are fully inside the window; that the review's Refresh,
Copy user proposal, Summary, User PATH and System PATH are fully inside it; and that the Diagnosis box still shows at least
100 DIPs. It writes expanded.png and expanded-refreshed.png.

Usage: pwsh -File default-window.ps1 -Exe <PathLens.App.exe> [-Out <folder>] [-ScalePercent 100] [-ExpandReview]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\path-lens\default-window' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-default-window' }),
  [ValidateRange(100, 300)][int]$ScalePercent = 100,
  [switch]$ExpandReview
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

function Get-PathReviewHeader($App) {
  # The header is the smallest element named "PATH review..." that can be operated (Invoke, Toggle or ExpandCollapse). Its text
  # block has the same name but no pattern, and the Expander's own element, once open, includes the review's content.
  $all = $App.Window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
  $header = $null
  foreach ($e in $all) {
    $r = $e.Current.BoundingRectangle
    if ($e.Current.Name -notmatch '^PATH review' -or $r.IsEmpty) { continue }
    $pattern = $null
    $operable = $e.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$pattern) -or
      $e.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$pattern) -or
      $e.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)
    if (-not $operable) { continue }
    if ($null -eq $header -or $r.Height -lt $header.Current.BoundingRectangle.Height) { $header = $e }
  }
  if ($null -eq $header) { throw 'Element not found by name: ^PATH review' }
  $header
}

function Expand-PathReview($App) {
  # Opens the review through the header's own pattern, as a user does. Returns the pattern used and its states.
  $header = Get-PathReviewHeader $App
  $pattern = $null
  if ($header.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)) {
    $before = [string]$pattern.Current.ExpandCollapseState
    if ($pattern.Current.ExpandCollapseState -ne [Windows.Automation.ExpandCollapseState]::Expanded) { $pattern.Expand() }
    return "ExpandCollapse: $before, then $($pattern.Current.ExpandCollapseState)"
  }
  if ($header.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) {
    $before = [string]$pattern.Current.ToggleState
    if ($pattern.Current.ToggleState -ne [Windows.Automation.ToggleState]::On) { $pattern.Toggle() }
    return "Toggle: $before, then $($pattern.Current.ToggleState)"
  }
  $invoke = $null
  if ($header.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$invoke)) { $invoke.Invoke(); return 'Invoke' }
  throw 'The PATH review header supports no ExpandCollapse, Toggle or Invoke pattern.'
}

function Get-PathReviewCandidates($App) {
  # Every element named "PATH review...", with its control type, the patterns it supports and its box. For diagnosis only.
  $all = $App.Window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
  foreach ($e in $all) {
    if ($e.Current.Name -notmatch '^PATH review') { continue }
    $pattern = $null
    $patterns = @(
      if ($e.TryGetCurrentPattern([Windows.Automation.InvokePattern]::Pattern, [ref]$pattern)) { 'Invoke' }
      if ($e.TryGetCurrentPattern([Windows.Automation.TogglePattern]::Pattern, [ref]$pattern)) { 'Toggle' }
      if ($e.TryGetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$pattern)) { 'ExpandCollapse' }
    )
    "$($e.Current.ControlType.ProgrammaticName) [$($patterns -join ',')] offscreen $($e.Current.IsOffscreen), $(Format-Box (Get-FoundryElementBox $e))"
  }
}

function Measure-ExpandedReview($App, [string]$Label, $Window) {
  # With the review open: the fields that must stay fully inside the window, the review's own controls, and the Diagnosis box,
  # which must show at least 100 DIPs. A control with no bounds is reported with its IsOffscreen flag. Each problem names the
  # state it was found in ("as opened" or "after Refresh").
  $elements = [ordered]@{}
  foreach ($id in 'SettingsButton', 'Command', 'ShellChoice', 'WorkingFolder', 'Diagnose', 'CopyReport', 'Status') {
    $elements[$id] = Find-FoundryElement $App $id
  }
  $elements['PATH review header'] = Get-PathReviewHeader $App
  $elements['Refresh'] = Find-FoundryElement $App 'Refresh' -ByName
  $elements['Copy user proposal'] = Find-FoundryElement $App 'Copy user proposal' -ByName
  $elements['Summary'] = Find-FoundryElement $App 'Summary'
  $elements['User PATH'] = Find-FoundryElement $App 'UserPath'
  $elements['System PATH'] = Find-FoundryElement $App 'MachinePath'
  $elements['CommandReport (Diagnosis)'] = Find-FoundryElement $App 'CommandReport'
  $summary["pathReviewCandidates ($Label)"] = @(Get-PathReviewCandidates $App)
  foreach ($id in @($elements.Keys)) {
    $box = Get-FoundryElementBox $elements[$id]
    $text = if ($box.Empty) { "no bounds (IsOffscreen $($elements[$id].Current.IsOffscreen))" } else { Format-Box $box }
    $controls["$Label | $id"] = $text
    if ($id -eq 'CommandReport (Diagnosis)') { continue }
    if (-not (Test-FoundryBoxInside $box $Window)) { $problems.Add("${Label}: $id is not fully inside the window: $text") }
  }
  $diagnosis = Get-FoundryElementBox $elements['CommandReport (Diagnosis)']
  $visible = Get-VisibleHeight $diagnosis $Window
  $summary["diagnosisVisibleDip ($Label)"] = ConvertTo-Dip $visible
  if ($visible -lt (100 * $f)) { $problems.Add("${Label}: the Diagnosis box shows $(ConvertTo-Dip $visible) DIP of its height inside the window (at least 100)") }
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
  if ($ExpandReview) {
    $summary['pathReviewHeader'] = (Get-PathReviewHeader $app).Current.ControlType.ProgrammaticName
    $summary['pathReviewOpened'] = Expand-PathReview $app
    [void](Find-FoundryElement $app 'UserPath')   # the review's controls are in the tree once it is open
    Start-Sleep -Milliseconds 800                  # the expand animation and the layout pass
    Save-FoundryWindowImage $app (Join-Path $Out 'expanded.png') | Out-Null
    Measure-ExpandedReview $app 'as opened' (Get-FoundryWindowFrame -App $app)
    (Find-FoundryElement $app 'Refresh' -ByName).GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    Wait-FoundryText $app 'Summary' -Pattern 'Refresh to inspect PATH' -Not | Out-Null
    Start-Sleep -Milliseconds 800
    Save-FoundryWindowImage $app (Join-Path $Out 'expanded-refreshed.png') | Out-Null
    Measure-ExpandedReview $app 'after Refresh' (Get-FoundryWindowFrame -App $app)
  }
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
