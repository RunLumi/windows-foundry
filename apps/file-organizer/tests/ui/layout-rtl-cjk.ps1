<#
Release checklist item 5 (docs/releases/file-organizer.md): the layout in right-to-left and CJK locales, in the real UI.

Right-to-left: ar-SA and he-IL. Their window direction comes from each locale's Root.FlowDirection resource, which
LocaleResourceTests.cs checks. CJK: ja-JP, ko-KR, zh-CN and zh-TW, whose lines are taller and glyphs wider than the
Latin locales.

For each language the drive runs two checks:
  - the confirm form, through long-labels.ps1 (the same title, field, pinned-row, accessible-name and pixel checks as the
    release gate), with four invoices read, at -FormHeight DIPs high for the 720 and 683 DIPs wide forms (the two
    release-gate widths) and at -WideHeight DIPs high for the 1024 DIPs wide form (the regular layout). Each run writes its
    own PNG and long-labels.json;
  - the main window at 1024 x -WideHeight DIPs with nothing read: every interactive control that is on screen lies inside
    the window and has an accessible name. Its PNG is saved for review.

The defaults (720 and 800 DIPs) are the 100% gate. -ScalePercent 150 (checklist 4, dpi-scale-gates.ps1) sets the display's
DPI scale for the run and restores it. Sizes are DIPs, resized in physical pixels; every pixel threshold in long-labels.ps1
scales with it. The display must allow the scale, and the work area must hold the window's height: at 150% on a 1920 x
1080 display with the taskbar, that is 1008 physical pixels, so 670 DIPs.

The drive checks geometry and names. It does not judge wording or whether text fits by eye: a label cut off inside its
button, or a translation that reads badly, is judged from the saved PNGs. A pass here is not the human review of the
translations that checklist item 5 also requires.

Usage: pwsh -File layout-rtl-cjk.ps1 -Exe <FileOrganizer.App.exe> [-Out <folder>] [-FormHeight 720] [-WideHeight 800] [-ScalePercent 100]
Exit code 0 means every check passed in every language. The run's summary is written to <Out>\layout-rtl-cjk.json.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\file-organizer\layout-rtl-cjk' } else { Join-Path ([IO.Path]::GetTempPath()) 'invoice-layout-rtl-cjk-ui' }),
  [int]$FormHeight = 720,
  [int]$WideHeight = 800,
  [ValidateRange(100, 300)][int]$ScalePercent = 100
)
$ErrorActionPreference = 'Stop'
$scale = $ScalePercent / 100.0   # DIPs to physical pixels
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path

$languages = 'ar-SA', 'he-IL', 'ja-JP', 'ko-KR', 'zh-CN', 'zh-TW'
$formSizes = @(@(720, $FormHeight), @(683, $FormHeight), @(1024, $WideHeight))
$failed = [Collections.Generic.List[string]]::new()
$runs = [Collections.Generic.List[object]]::new()

function Test-MainWindow([string]$Language) {
  $folder = Join-Path $Out $Language
  New-Item -ItemType Directory -Force -Path $folder | Out-Null
  $failures = [Collections.Generic.List[string]]::new()
  $app = $null
  try {
    $app = Start-FoundryApp -Exe $Exe -Environment @{ FOUNDRY_UI_LANGUAGE = $Language }
    [void](Assert-FoundryForeground $app)
    $app.Window.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([Windows.Automation.WindowVisualState]::Normal)
    $transform = $app.Window.GetCurrentPattern([Windows.Automation.TransformPattern]::Pattern)
    if ($ScalePercent -ne 100) { $work = [FoundryUi.Display]::WorkArea(); $transform.Move($work[0], $work[1]) }   # top left of the work area
    $transform.Resize([int][math]::Round(1024 * $scale), [int][math]::Round($WideHeight * $scale))
    Start-Sleep -Milliseconds 800
    [void](Find-FoundryElement $app 'Folder')
    $shot = Save-FoundryWindowImage $app (Join-Path $folder 'main-window.png')
    $expectedDpi = [int](96 * $ScalePercent / 100)
    if ($shot.Dpi -ne $expectedDpi) { $failures.Add("$Language main window: the app reports $($shot.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }
    $win = $app.Window.Current.BoundingRectangle
    $interactive = 'Button|Edit|CheckBox|RadioButton|ComboBox|ListItem|MenuItem|Hyperlink|Slider|TabItem|ToggleButton'
    $controls = [Collections.Generic.List[object]]::new()
    $all = $app.Window.FindAll([Windows.Automation.TreeScope]::Descendants, [Windows.Automation.Condition]::TrueCondition)
    foreach ($e in $all) {
      $c = $e.Current
      if (-not $c.ControlType) { continue }
      $type = $c.ControlType.ProgrammaticName -replace '^ControlType\.', ''
      if ($type -notmatch "^($interactive)$" -or $c.IsOffscreen) { continue }
      $controls.Add([pscustomobject]@{ Type = $type; Id = $c.AutomationId; Name = $c.Name; Rect = $c.BoundingRectangle })
    }
    $unnamed = @($controls | Where-Object { -not $_.Name.Trim() })
    if ($unnamed.Count) { $failures.Add("$Language main window: $($unnamed.Count) control(s) without an accessible name: $((($unnamed | ForEach-Object { "$($_.Type) $($_.Id)" }) -join ', '))") }
    # A control on screen must lie inside the window's bounds (2 px tolerance for the frame); a clipped or pushed-out
    # command shows up here even when it has a name.
    $outside = @($controls | Where-Object { $_.Rect.IsEmpty -or $_.Rect.Left -lt $win.Left - 2 -or $_.Rect.Right -gt $win.Right + 2 -or $_.Rect.Top -lt $win.Top - 2 -or $_.Rect.Bottom -gt $win.Bottom + 2 })
    if ($outside.Count) { $failures.Add("$Language main window: $($outside.Count) control(s) on screen but outside the window: $((($outside | ForEach-Object { "$($_.Type) $($_.Id)" }) -join ', '))") }
    $result = [ordered]@{
      passed = ($failures.Count -eq 0); failures = @($failures)
      layout = [ordered]@{ language = $Language; windowWidth = [math]::Round($win.Width); windowHeight = [math]::Round($win.Height); image = (Split-Path $shot.Path -Leaf); dpi = $shot.Dpi; interactive = $controls.Count; unnamed = $unnamed.Count; outsideWindow = $outside.Count }
    }
  } finally {
    if ($app) { Stop-FoundryApp $app }
  }
  $result | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $folder 'main-window.json') -Encoding utf8
  $result
}

$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  foreach ($language in $languages) {
    foreach ($size in $formSizes) {
      $w = $size[0]; $h = $size[1]
      Write-Host "== confirm form, $language at $w x $h DIPs ($ScalePercent%)"
      & pwsh -NoProfile -File (Join-Path $here 'long-labels.ps1') -Exe $Exe -Out (Join-Path $Out "$language\confirm-$w") -Language $language -Width $w -Height $h -ScalePercent $ScalePercent
      $ok = ($LASTEXITCODE -eq 0)
      $runs.Add([ordered]@{ check = 'confirm-form'; language = $language; width = $w; height = $h; passed = $ok })
      if (-not $ok) { $failed.Add("confirm form in $language at $w x $h") }
    }
    Write-Host "== main window, $language at 1024 x $WideHeight DIPs ($ScalePercent%)"
    try {
      $main = Test-MainWindow $language
      $runs.Add([ordered]@{ check = 'main-window'; language = $language; width = 1024; height = $WideHeight; passed = $main.passed })
      foreach ($f in $main.failures) { $failed.Add($f) }
    } catch {
      $runs.Add([ordered]@{ check = 'main-window'; language = $language; width = 1024; height = $WideHeight; passed = $false })
      $failed.Add("main window in $language threw: $($_.Exception.Message)")
    }
  }
} finally {
  if ($null -ne $previousScale) { Set-FoundryDpiScale -Percent $previousScale | Out-Null }
}

[ordered]@{
  passed = ($failed.Count -eq 0); languages = $languages; scalePercent = $ScalePercent; failures = @($failed); runs = @($runs)
  os = [Environment]::OSVersion.VersionString; arch = $env:PROCESSOR_ARCHITECTURE; ranAt = (Get-Date).ToString('o')
} | ConvertTo-Json -Depth 6 | Set-Content -Path (Join-Path $Out 'layout-rtl-cjk.json') -Encoding utf8
if ($failed.Count) { $failed | ForEach-Object { Write-Host "FAIL $_" }; throw "Right-to-left and CJK layout failed: $($failed.Count) check(s)" }
Write-Host "PASS: confirm form at 720, 683 and 1024 DIPs (heights $FormHeight and $WideHeight) and the main window at 1024 x $WideHeight DIPs, $ScalePercent%, in $($languages -join ', ')"
