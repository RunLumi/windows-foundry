<#
Document Change Evidence in light theme, dark theme and each of Windows' four high contrast schemes, at its default window
size and a DPI scale. ROADMAP lists "light, dark and high contrast at 150%" as not verified; this drive measures it, with
the colour checks of file-organizer's themes.ps1 (its release checklist, item 4) and the geometry of default-window.ps1.

It launches the published exe without resizing it, so the window opens at the size the app sets. It checks the launch
focus, then types one line into each field and presses no other key. In each mode it checks that:
  - the app reports 96 x scale / 100 dpi, so the scale is really in effect;
  - the window's visible frame (DWM) lies inside the work area, so none of it is off screen;
  - Settings, Compare clauses, Cancel and the status line lie inside the window, so no control is cut off;
  - Previous version, the first field, is whole inside the fields panel and inside the window;
  - focus is in Previous version at launch;
  - every interactive control has an accessible name;
  - Light and Dark: the window follows the theme (median luminance above 0.75 in Light, below 0.25 in Dark);
  - each high contrast scheme applied (the window and window text system colours equal its theme file's values), and the
    window is drawn only in system colours (no off-palette pixels and no filled areas in another colour).
A PNG is saved for each mode. The app theme, the high contrast setting and its scheme values, and the display scale are
restored in finally blocks.

High contrast and the app theme are per-user settings, not admin. The drive changes them while it runs, so it refuses to
run outside GitHub Actions unless -AllowSystemChanges is given. It sends no keys and no mouse input. The colour helpers
are in tools/uitest/FoundryContrast.psm1; the window and element geometry in tools/uitest/FoundryUi.psm1.

Usage: pwsh -File themes.ps1 -Exe <LocalAiWorkbench.App.exe> [-Out <folder>] [-AllowSystemChanges] [-ScalePercent 100]
Exit code 0 means every check passed; the summary is written to <Out>\themes.json.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\local-ai-workbench\themes' } else { Join-Path ([IO.Path]::GetTempPath()) 'document-change-themes' }),
  [double]$MaxOffPalette = 0.005,
  [switch]$AllowSystemChanges,
  [ValidateRange(100, 300)][int]$ScalePercent = 100
)
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS -and -not $AllowSystemChanges) { throw 'This script switches Windows high contrast and the app theme on and off. Run it on GitHub Actions, or pass -AllowSystemChanges.' }
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryContrast.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$f = $ScalePercent / 100.0     # physical pixels per DIP
$expectedDpi = [int](96 * $ScalePercent / 100)
$failures = [Collections.Generic.List[string]]::new()
$results = [Collections.Generic.List[object]]::new()

function ConvertTo-Dip([double]$Pixels) { [math]::Round($Pixels / $f, 1) }
function Format-Box($Box) {
  if (-not $Box) { return 'none' }
  if ($Box.Empty) { return 'no bounds' }
  "left $(ConvertTo-Dip $Box.Left), top $(ConvertTo-Dip $Box.Top), right $(ConvertTo-Dip $Box.Right), bottom $(ConvertTo-Dip $Box.Bottom) DIP"
}

# Light and Dark, then each of Windows' high contrast schemes, by the display names Windows uses. Each theme file is in
# %WINDIR%\Resources\Ease of Access Themes and lists the window colours its scheme applies.
$modes = @(
  @{ Name = 'Light'; Kind = 'Light'; Image = 'light.png' }
  @{ Name = 'Dark'; Kind = 'Dark'; Image = 'dark.png' }
  @{ Name = 'High Contrast Black'; Kind = 'HighContrast'; Theme = 'hcblack.theme'; Image = 'highcontrast-black.png' }
  @{ Name = 'High Contrast White'; Kind = 'HighContrast'; Theme = 'hcwhite.theme'; Image = 'highcontrast-white.png' }
  @{ Name = 'High Contrast #1'; Kind = 'HighContrast'; Theme = 'hc1.theme'; Image = 'highcontrast-1.png' }
  @{ Name = 'High Contrast #2'; Kind = 'HighContrast'; Theme = 'hc2.theme'; Image = 'highcontrast-2.png' }
)

$hcBefore = Get-FoundryHighContrast
$hcRegistryBefore = Get-FoundryHighContrastRegistry
$themeBefore = $null
$themeChanged = $false
$previousScale = $null
try {
  if ($ScalePercent -ne 100) { $previousScale = Set-FoundryDpiScale -Percent $ScalePercent }
  # The work area in physical pixels, read after the scale is set: left, top, right, bottom.
  $area = [FoundryUi.Display]::WorkArea()
  $work = [pscustomobject]@{ Left = $area[0]; Top = $area[1]; Right = $area[2]; Bottom = $area[3]; Empty = $false }
  foreach ($spec in $modes) {
    $mode = $spec.Name
    try {
      $scheme = $null
      if ($spec.Kind -eq 'HighContrast') {
        $scheme = Set-FoundryHighContrastScheme -Scheme $mode -ThemeFile $spec.Theme
        if (-not $scheme.Applied) {
          $failures.Add(('{0}: the scheme did not apply; its window and window text are #{1:X6} and #{2:X6}, and its theme file {3} lists #{4:X6} and #{5:X6}' -f $mode, $scheme.Window, $scheme.WindowText, $spec.Theme, $scheme.ExpectedWindow, $scheme.ExpectedWindowText))
        }
      } else {
        $before = Set-FoundryAppTheme -Theme $spec.Kind
        if (-not $themeChanged) { $themeBefore = $before; $themeChanged = $true }
      }
      $app = Start-FoundryApp -Exe $Exe
      try {
        Assert-FoundryForeground $app
        Start-Sleep -Milliseconds 800   # the first layout pass
        # Launch focus: the app puts it in Previous version once that field is ready. Wait up to 5 s for it.
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $focus = Get-FoundryFocus $app
        while ($focus.AutomationId -ne 'Before' -and $clock.ElapsedMilliseconds -lt 5000) {
          Start-Sleep -Milliseconds 200
          $focus = Get-FoundryFocus $app
        }
        # One short line in each field, set through the value pattern, so the text is drawn in each theme.
        Set-FoundryValue $app 'Before' 'Fee due in 30 days.'
        Set-FoundryValue $app 'After' 'Fee due in 45 days.'
        Start-Sleep -Milliseconds 500
        $shot = Save-FoundryWindowImage $app (Join-Path $Out $spec.Image)
        if ($shot.Dpi -ne $expectedDpi) { $failures.Add("${mode}: the app reports $($shot.Dpi) dpi, not $expectedDpi for a $ScalePercent% display") }

        $frame = Get-FoundryWindowFrame $app
        $boxes = @{}
        foreach ($id in 'SettingsButton', 'Run', 'Cancel', 'Status', 'Before') { $boxes[$id] = Get-FoundryElementBox (Find-FoundryElement $app $id) }
        $scroller = Get-FoundryScrollAncestor (Find-FoundryElement $app 'Before')
        $panel = if ($scroller) { Get-FoundryElementBox $scroller } else { $null }

        if (-not (Test-FoundryBoxInside -Box $frame -Container $work)) { $failures.Add("${mode}: the window ($(Format-Box $frame)) is not inside the work area ($(Format-Box $work))") }
        foreach ($id in 'SettingsButton', 'Run', 'Cancel', 'Status') {
          if (-not (Test-FoundryBoxInside -Box $boxes[$id] -Container $frame)) { $failures.Add("${mode}: $id is not fully inside the window: $(Format-Box $boxes[$id])") }
        }
        if (-not $panel) { $failures.Add("${mode}: no scroll viewer holds the fields") }
        $firstFieldWhole = [bool]$panel -and (Test-FoundryBoxInside -Box $boxes['Before'] -Container $panel) -and (Test-FoundryBoxInside -Box $boxes['Before'] -Container $frame)
        if (-not $firstFieldWhole) { $failures.Add("${mode}: Previous version is not whole inside its panel and the window: field $(Format-Box $boxes['Before']), panel $(Format-Box $panel)") }
        if ($focus.AutomationId -ne 'Before') { $failures.Add("${mode}: focus at launch is on '$($focus.AutomationId)' ($($focus.Name)), not Previous version") }
        $unnamed = @(Get-FoundryAccessibilityIssues $app)
        if ($unnamed.Count) { $failures.Add("${mode}: $($unnamed.Count) control(s) without an accessible name: $(($unnamed | ForEach-Object { "$($_.Type) $($_.AutomationId)" }) -join ', ')") }

        $entry = [ordered]@{
          mode = $mode; image = $spec.Image; dpi = $shot.Dpi
          windowDip = "$(ConvertTo-Dip ($frame.Right - $frame.Left)) x $(ConvertTo-Dip ($frame.Bottom - $frame.Top))"
          firstFieldWhole = $firstFieldWhole; focusAtLaunch = $focus.AutomationId; unnamedControls = $unnamed.Count
        }
        if ($spec.Kind -eq 'HighContrast') {
          $palette = Get-FoundryPalette
          $pal = Test-FoundryPalette -Path $shot.Path -Width $shot.Width -Palette $palette
          $entry.schemeApplied = $scheme.Applied; $entry.schemeMethod = $scheme.Method; $entry.schemeRecorded = $scheme.Recorded
          $entry.palette = ($palette | ForEach-Object { '#{0:X6}' -f $_ }) -join ' '
          $entry.offPalette = $pal.OffPalette; $entry.topOffPalette = $pal.TopOffPalette
          $entry.filledOffPalette = $pal.FilledOffPalette; $entry.topFilledOffPalette = $pal.TopFilledOffPalette
          if ($pal.FilledOffPalette -gt $MaxOffPalette) { $failures.Add("${mode}: $([math]::Round($pal.FilledOffPalette * 100, 2))% of pixels are filled areas in colours that are not high contrast colours (limit $($MaxOffPalette * 100)%): $($pal.TopFilledOffPalette)") }
          if ($pal.OffPalette -gt $MaxOffPalette) { $failures.Add("${mode}: $([math]::Round($pal.OffPalette * 100, 2))% of pixels are not high contrast colours (limit $($MaxOffPalette * 100)%): $($pal.TopOffPalette)") }
        } else {
          $lum = Get-FoundryMedianLuminance -Path $shot.Path
          $entry.medianLuminance = [math]::Round($lum, 3)
          if ($spec.Kind -eq 'Light' -and $lum -lt 0.75) { $failures.Add("Light: median luminance $([math]::Round($lum, 3)); the window does not follow the light theme") }
          if ($spec.Kind -eq 'Dark' -and $lum -gt 0.25) { $failures.Add("Dark: median luminance $([math]::Round($lum, 3)); the window does not follow the dark theme") }
        }
        $results.Add($entry)
        Write-Host (($entry.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')
      } finally { Stop-FoundryApp -App $app }
    } catch {
      $failures.Add("${mode}: drive error: $($_.Exception.Message)")
    }
  }
} catch {
  $failures.Add("drive error: $($_.Exception.Message)")
} finally {
  try { Restore-FoundryHighContrast -On $hcBefore -Registry $hcRegistryBefore } catch { $failures.Add("the high contrast setting could not be restored: $($_.Exception.Message)") }
  if ($themeChanged) { Restore-FoundryAppTheme $themeBefore }
  if ($null -ne $previousScale) { try { Set-FoundryDpiScale -Percent $previousScale | Out-Null } catch { $failures.Add("the display scale could not be restored: $($_.Exception.Message)") } }
}

[ordered]@{
  passed = ($failures.Count -eq 0); scalePercent = $ScalePercent; highContrastBefore = $hcBefore
  failures = @($failures); modes = @($results)
  os = [Environment]::OSVersion.VersionString; arch = $env:PROCESSOR_ARCHITECTURE; ranAt = (Get-Date).ToString('o')
} | ConvertTo-Json -Depth 5 | Set-Content -Path (Join-Path $Out 'themes.json') -Encoding utf8
if ($failures.Count) { $failures | ForEach-Object { Write-Host "FAIL $_" }; exit 1 }
Write-Host "PASS: Document Change Evidence in light, dark and the four high contrast schemes at $ScalePercent% scale ($($results.Count) modes): each window is in the work area, the first field is whole, and the colours follow each theme."
