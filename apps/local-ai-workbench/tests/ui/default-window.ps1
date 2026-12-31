<#
Document Change Evidence at its default window size and a DPI scale (layout gate). ROADMAP, Platform: "At the default
window size, fields are cut off or hidden ... Seen at 150%." This drive measures that with real UI Automation geometry.
It launches the published exe without resizing it, so the window opens at the size the app sets, and it presses no keys.

At -ScalePercent (default 100; the display is changed only for other values, and restored afterwards) it checks that:
  - the app reports 96 x scale / 100 dpi on its launch capture (launch.png), so the scale is really in effect;
  - Settings, Compare clauses, Cancel and the status line are fully inside the window, so no control is cut off by its edge;
  - the Results box shows at least 80 DIPs of its height inside the window (its header and about three lines of text);
  - the fields panel (the scroll viewer that holds Previous version and New version) shows at least 110 DIPs inside the
    window, so one field with its header is visible without scrolling.
The window is measured by its DWM extended frame (the visible window, without the invisible resize border). DIPs are
physical pixels divided by the scale. The drive writes default-window.json, with every measured rectangle in DIPs, and
launch.png. Exit code 0 means every check passed.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app is activated through the shell, as
Start-FoundryApp does in tools/uitest/FoundryUi.psm1.

Usage: pwsh -File default-window.ps1 -Exe <LocalAiWorkbench.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-ScalePercent 100]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\local-ai-workbench\default-window' } else { Join-Path ([IO.Path]::GetTempPath()) 'document-change-default-window' }),
  [ValidateRange(100, 300)][int]$ScalePercent = 100,
  [string]$AppUserModelId = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$f = $ScalePercent / 100.0   # physical pixels per DIP
$problems = [Collections.Generic.List[string]]::new()
$summary = [ordered]@{ exe = $Exe; appUserModelId = $AppUserModelId; scalePercent = $ScalePercent }
$controls = [ordered]@{}

function ConvertTo-Dip([double]$Pixels) { [math]::Round($Pixels / $f, 1) }

function Get-Box($Element) {
  $r = $Element.Current.BoundingRectangle
  [pscustomobject]@{ Left = $r.Left; Top = $r.Top; Right = $r.Right; Bottom = $r.Bottom; Empty = $r.IsEmpty }
}

function Format-Box($Box) {
  if ($Box.Empty) { return 'no bounds' }
  "left $(ConvertTo-Dip $Box.Left), top $(ConvertTo-Dip $Box.Top), right $(ConvertTo-Dip $Box.Right), bottom $(ConvertTo-Dip $Box.Bottom) DIP"
}

function Test-Inside($Box, $Window) {
  # Fully inside the window, with a 2 px tolerance for rounding.
  return (-not $Box.Empty) -and $Box.Left -ge ($Window.Left - 2) -and $Box.Right -le ($Window.Right + 2) -and $Box.Top -ge ($Window.Top - 2) -and $Box.Bottom -le ($Window.Bottom + 2)
}

function Get-VisibleHeight($Box, $Window) {
  # The part of the box's height inside the window, in physical pixels.
  if ($Box.Empty) { return 0 }
  return [math]::Max(0, [math]::Min($Box.Bottom, $Window.Bottom) - [math]::Max($Box.Top, $Window.Top))
}

function Get-FrameBox($App) {
  # The visible window: the DWM extended frame. GetWindowRect includes the invisible resize border.
  $hwnd = [IntPtr]$App.Window.Current.NativeWindowHandle
  $v = [FoundryUi.Native+RECT]::new()
  if ([FoundryUi.Native]::DwmGetWindowAttribute($hwnd, 9, [ref]$v, 16) -ne 0) { throw 'DwmGetWindowAttribute failed' }
  [pscustomobject]@{ Left = $v.Left; Top = $v.Top; Right = $v.Right; Bottom = $v.Bottom; Empty = $false }
}

function Get-ScrollAncestor($Element) {
  # The nearest ancestor that scrolls: the scroll viewer that holds the fields. The text boxes have their own scrollers,
  # but those are inside them, not above them.
  $walker = [Windows.Automation.TreeWalker]::ControlViewWalker
  $node = $walker.GetParent($Element)
  while ($node -and $node.Current.ControlType.ProgrammaticName -ne 'ControlType.Window') {
    $pattern = $null
    if ($node.TryGetCurrentPattern([Windows.Automation.ScrollPattern]::Pattern, [ref]$pattern)) { return $node }
    $node = $walker.GetParent($node)
  }
  return $null
}

$app = $null
$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  $app = Start-FoundryApp -Exe $Exe -AppUserModelId $AppUserModelId
  Assert-FoundryForeground $app
  Start-Sleep -Milliseconds 800   # the first layout pass
  $launch = Save-FoundryWindowImage $app (Join-Path $Out 'launch.png')
  $summary['dpi'] = $launch.Dpi
  $expectedDpi = [int](96 * $ScalePercent / 100)
  if ($launch.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launch.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }

  $window = Get-FrameBox $app
  $summary['windowDip'] = "$(ConvertTo-Dip ($window.Right - $window.Left)) x $(ConvertTo-Dip ($window.Bottom - $window.Top))"
  $controls['window'] = Format-Box $window
  $boxes = @{}
  foreach ($id in 'SettingsButton', 'Run', 'Cancel', 'Status', 'Output', 'Before') {
    $boxes[$id] = Get-Box (Find-FoundryElement $app $id)
    $controls[$id] = Format-Box $boxes[$id]
  }
  foreach ($id in 'SettingsButton', 'Run', 'Cancel', 'Status') {
    if (-not (Test-Inside $boxes[$id] $window)) { $problems.Add("$id is not fully inside the window: $($controls[$id])") }
  }
  $resultsHeight = Get-VisibleHeight $boxes['Output'] $window
  if ($resultsHeight -lt (80 * $f)) { $problems.Add("Results shows $(ConvertTo-Dip $resultsHeight) DIP of its height inside the window (at least 80)") }
  $scroller = Get-ScrollAncestor (Find-FoundryElement $app 'Before')
  if (-not $scroller) { $problems.Add('no scroll viewer holds the fields') }
  else {
    $fields = Get-Box $scroller
    $controls['fieldsPanel'] = Format-Box $fields
    $fieldsHeight = Get-VisibleHeight $fields $window
    if ($fieldsHeight -lt (110 * $f)) { $problems.Add("the fields panel shows $(ConvertTo-Dip $fieldsHeight) DIP inside the window (at least 110)") }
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
Write-Host "Document Change Evidence default window at $ScalePercent%: $($summary['result']). Problems: $($problems.Count)."
foreach ($p in $problems) { Write-Host "  problem: $p" }
if ($problems.Count -gt 0) { exit 1 }
