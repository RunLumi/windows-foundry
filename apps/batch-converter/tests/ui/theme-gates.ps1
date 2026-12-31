<#
Marketplace Delivery Converter's core task in the dark app theme and in Windows' four high contrast schemes (accessibility
gate: contrast, keyboard and accessible names; ROADMAP, Product P0 - Marketplace Delivery Converter). The UI capture workflow
runs one drive per dispatch, so this script runs the gates in order, each in its own folder under -Out, and fails if any gate
fails:
  dark-1920x1080-100, dark-1024x768-100        the dark app theme at 100% on a 1920 x 1080 and a 1024 x 768 display
  hc-black-, hc-white-, hc-1-, hc-2- (each size) each of Windows' four high contrast schemes at 100% on the same two displays
In every gate keyboard-only.ps1 runs the whole core task with real key presses (Tab order, typed folders, a 120-photo batch,
a batch cancelled from the keyboard, the Settings flyout) and checks focus, the status line and the accessible names. This
script also checks the three images that the drive saves: launch.png, after-batch.png and after-cancel.png.
  - high contrast: the window is drawn only in the scheme's system colours (Test-FoundryPalette, the check that Port Doctor's
    theme-gates.ps1 uses): no off-palette pixels and no filled area in another colour;
  - dark theme: the window's median luminance is below 0.25.
Before a gate it applies the theme or the scheme and checks that it took effect (a scheme must apply: its window and window text
colours equal the ones in its theme file). After each gate it restores the setting it found, even when a check fails. Both
settings are per user, so the script refuses to run outside GitHub Actions unless -AllowSystemChanges is given. It presses keys
only through keyboard-only.ps1 and writes theme-gates.json with every gate's numbers.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the same gates run against the installed app, and
keyboard-only.ps1 receives the same argument. Without it the published exe is started directly.

Usage: pwsh -File theme-gates.ps1 -Exe <BatchConverter.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-AllowSystemChanges]
Exit code 0 means every gate passed.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$AppUserModelId = '',
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\batch-converter\theme-gates' } else { Join-Path ([IO.Path]::GetTempPath()) 'batch-converter-theme-gates' }),
  [double]$MaxOffPalette = 0.005,
  [switch]$AllowSystemChanges
)
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS -and -not $AllowSystemChanges) { throw 'This drive changes the app theme or Windows high contrast. Run it on GitHub Actions, or pass -AllowSystemChanges.' }
Add-Type -AssemblyName System.Drawing
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryContrast.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$keyboardScript = Join-Path $here 'keyboard-only.ps1'
# The Windows high contrast schemes by the name Windows shows, and their theme files (in %WINDIR%\Resources\Ease of Access Themes).
$themeFiles = @{ 'High Contrast Black' = 'hcblack.theme'; 'High Contrast White' = 'hcwhite.theme'; 'High Contrast #1' = 'hc1.theme'; 'High Contrast #2' = 'hc2.theme' }
$darkTheme = 'Dark'
$hcGates = [ordered]@{ 'hc-black' = 'High Contrast Black'; 'hc-white' = 'High Contrast White'; 'hc-1' = 'High Contrast #1'; 'hc-2' = 'High Contrast #2' }
# The dark gates run first. The order and the settle delays below follow Port Doctor's theme-gates.ps1, where the first run's
# dark gate at 1024 x 768 launched in the light theme after four high contrast gates; the registry values are recorded per gate.
$displays = @(@{ Width = 1920; Height = 1080 }, @{ Width = 1024; Height = 768 })
$failed = [Collections.Generic.List[string]]::new()
$report = [ordered]@{ exe = $Exe; appUserModelId = $AppUserModelId; maxOffPalette = $MaxOffPalette; gates = [ordered]@{} }

function Get-PngWidth([string]$Path) {
  $bmp = [Drawing.Bitmap]::new($Path)
  try { return $bmp.Width } finally { $bmp.Dispose() }
}

function Get-AppsUseLightTheme {
  (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme
}

function Invoke-ThemeGate([string]$Name, [string]$AppTheme, [string]$HighContrast) {
  $dir = Join-Path $Out $Name
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $problems = [Collections.Generic.List[string]]::new()
  $gate = [ordered]@{}
  $hcBefore = Get-FoundryHighContrast
  $hcRegistryBefore = Get-FoundryHighContrastRegistry
  $themeBefore = $null
  $themeChanged = $false
  $hcChanged = $false
  $palette = $null
  try {
    if ($AppTheme) {
      $themeBefore = Set-FoundryAppTheme -Theme $AppTheme
      $themeChanged = $true
      Start-Sleep -Seconds 3
      $gate['appsUseLightTheme before the run (0 is dark)'] = Get-AppsUseLightTheme
    }
    if ($HighContrast) {
      $hcChanged = $true
      $scheme = Set-FoundryHighContrastScheme -Scheme $HighContrast -ThemeFile $themeFiles[$HighContrast]
      $gate['scheme'] = [ordered]@{ applied = $scheme.Applied; method = $scheme.Method; window = ('#{0:X6}' -f $scheme.Window); windowText = ('#{0:X6}' -f $scheme.WindowText) }
      if (-not $scheme.Applied) {
        $problems.Add(('{0}: the scheme did not apply; its window and window text are #{1:X6} and #{2:X6}, and its theme file lists #{3:X6} and #{4:X6}' -f $HighContrast, $scheme.Window, $scheme.WindowText, $scheme.ExpectedWindow, $scheme.ExpectedWindowText))
      }
      $palette = Get-FoundryPalette
    }
    # keyboard-only.ps1 takes no scale argument: the display scale is set by the caller (Invoke-FoundryAtDisplayScale below).
    $keyboardArgs = @('-NoProfile', '-File', $keyboardScript, '-Exe', $Exe, '-Out', $dir)
    if ($AppUserModelId) { $keyboardArgs += @('-AppUserModelId', $AppUserModelId) }
    & pwsh @keyboardArgs
    if ($LASTEXITCODE -ne 0) { $problems.Add("the keyboard-only core task failed (see keyboard-only.json in $Name)") }
    if ($AppTheme) { $gate['appsUseLightTheme after the run (0 is dark)'] = Get-AppsUseLightTheme }
    foreach ($shot in 'launch.png', 'after-batch.png', 'after-cancel.png') {
      $path = Join-Path $dir $shot
      if (-not (Test-Path -LiteralPath $path)) { $problems.Add("$shot was not saved"); continue }
      if ($HighContrast) {
        $pal = Test-FoundryPalette -Path $path -Width (Get-PngWidth $path) -Palette $palette
        $gate["colours ($shot)"] = [ordered]@{ offPalette = $pal.OffPalette; topOffPalette = $pal.TopOffPalette; filledOffPalette = $pal.FilledOffPalette; topFilledOffPalette = $pal.TopFilledOffPalette }
        if ($pal.FilledOffPalette -gt $MaxOffPalette) { $problems.Add("${shot}: $([math]::Round($pal.FilledOffPalette * 100, 2))% of pixels are filled areas in colours that are not high contrast colours (limit $($MaxOffPalette * 100)%): $($pal.TopFilledOffPalette)") }
        if ($pal.OffPalette -gt $MaxOffPalette) { $problems.Add("${shot}: $([math]::Round($pal.OffPalette * 100, 2))% of pixels are not high contrast colours (limit $($MaxOffPalette * 100)%): $($pal.TopOffPalette)") }
      } else {
        $lum = Get-FoundryMedianLuminance -Path $path
        $gate["luminance ($shot)"] = [math]::Round($lum, 3)
        if ($lum -gt 0.25) { $problems.Add("${shot}: median luminance $([math]::Round($lum, 3)); the window does not follow the dark theme") }
      }
    }
  } catch {
    $problems.Add("gate error: $($_.Exception.Message)")
  } finally {
    if ($hcChanged) {
      try { Restore-FoundryHighContrast -On $hcBefore -Registry $hcRegistryBefore } catch { $problems.Add("the high contrast setting could not be restored: $($_.Exception.Message)") }
      Start-Sleep -Seconds 5   # let Windows finish applying the restored theme before the next gate
    }
    if ($themeChanged) { try { Restore-FoundryAppTheme $themeBefore } catch { $problems.Add("the app theme could not be restored: $($_.Exception.Message)") } }
  }
  $gate['problems'] = @($problems)
  $gate['result'] = if ($problems.Count -eq 0) { 'passed' } else { 'failed' }
  $report.gates[$Name] = $gate
  Write-Host "== $Name : $($gate['result']) ($($problems.Count) problems)"
  foreach ($p in $problems) { Write-Host "   problem: $p" }
  if ($problems.Count) { $failed.Add($Name) }
}

foreach ($display in $displays) {
  $size = "$($display.Width)x$($display.Height)-100"
  Invoke-FoundryAtDisplayScale -Width $display.Width -Height $display.Height -Percent 100 -ScriptBlock {
    Invoke-ThemeGate "dark-$size" $darkTheme $null
  }
}
foreach ($display in $displays) {
  $size = "$($display.Width)x$($display.Height)-100"
  Invoke-FoundryAtDisplayScale -Width $display.Width -Height $display.Height -Percent 100 -ScriptBlock {
    foreach ($key in $hcGates.Keys) {
      $scheme = $hcGates[$key]
      Invoke-ThemeGate "$key-$size" $null $scheme
    }
  }
}

Set-Content -LiteralPath (Join-Path $Out 'theme-gates.json') -Value ($report | ConvertTo-Json -Depth 8) -Encoding utf8
if ($failed.Count) { throw "Marketplace Delivery Converter theme gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the core task passed in the dark theme and in the four high contrast schemes, at 100% on 1920 x 1080 and 1024 x 768; every saved image was drawn in the scheme''s system colours (high contrast) or below luminance 0.25 (dark).'
