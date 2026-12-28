<#
Command Doctor at its default window size, at 100% and 150% scale, for the UI capture workflow (ROADMAP, Platform: fields are
cut off at the default window size, seen at 150%). The workflow runs one drive per dispatch, so this script runs the gates in
order, each in its own folder under -Out, and fails if any gate fails:
  default-window-1024x768-100  the default window size at 100% on the runner's own 1024 x 768 display, where the old
                               window measured 754 x 512 DIPs (default-window.ps1)
  default-window-100           the default window size at 100% on a 1920 x 1080 display (default-window.ps1)
  default-window-150           the default window size at 150% on a 1920 x 1080 display (default-window.ps1 -ScalePercent 150)
  review-open-1024x768-100     the PATH review open at the default window size, on the 1024 x 768 display at 100%
                               (default-window.ps1 -ExpandReview): with the page at the top, the Diagnosis box shows at least
                               100 DIPs; with the page scrolled to the bottom, the review's controls and the status line are inside
  review-open-100              the same on a 1920 x 1080 display at 100%
  review-open-150              the same on a 1920 x 1080 display at 150%
  keyboard-only-150            the keyboard-only core task, maximized, at 150% on a 1920 x 1080 display
                               (keyboard-only.ps1 -ScalePercent 150)
  review-open-dark-1024x768-100, review-open-dark-150
                               the PATH review open at the default window size in the dark app theme (default-window.ps1 -AppTheme Dark)
  review-open-hc-<scheme>-1024x768-100, review-open-hc-<scheme>-150
                               the same in each of Windows' four high contrast schemes (black, white, 1 and 2); every saved image is
                               checked for system colours only (default-window.ps1 -HighContrast)
The mode is changed for each block and restored afterwards, even when a gate fails. Every gate runs even when an earlier one
fails. Exit code 0 means every gate passed.

Usage: pwsh -File dpi-scale-gates.ps1 -Exe <PathLens.App.exe> [-Out <folder>]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\path-lens\dpi-scale-gates' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-dpi-scale-gates' })
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$failed = [Collections.Generic.List[string]]::new()

function Invoke-Gate([string]$Name, [string]$Script, [string[]]$Arguments) {
  Write-Host "== $Name"
  & pwsh -NoProfile -File (Join-Path $here $Script) -Exe $Exe -Out (Join-Path $Out $Name) @Arguments
  if ($LASTEXITCODE -ne 0) { $failed.Add($Name) }
}

Invoke-FoundryAtDisplayScale -Width 1024 -Height 768 -Percent 100 -ScriptBlock {
  Invoke-Gate 'default-window-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100')
  Invoke-Gate 'review-open-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview')
  Invoke-Gate 'review-open-dark-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview', '-AppTheme', 'Dark')
  Invoke-Gate 'review-open-hc-black-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview', '-HighContrast', 'High Contrast Black')
  Invoke-Gate 'review-open-hc-white-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview', '-HighContrast', 'High Contrast White')
  Invoke-Gate 'review-open-hc-1-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview', '-HighContrast', 'High Contrast #1')
  Invoke-Gate 'review-open-hc-2-1024x768-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview', '-HighContrast', 'High Contrast #2')
}
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 100 -ScriptBlock {
  Invoke-Gate 'default-window-100' 'default-window.ps1' @('-ScalePercent', '100')
  Invoke-Gate 'review-open-100' 'default-window.ps1' @('-ScalePercent', '100', '-ExpandReview')
}
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 150 -ScriptBlock {
  Invoke-Gate 'default-window-150' 'default-window.ps1' @('-ScalePercent', '150')
  Invoke-Gate 'review-open-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview')
  Invoke-Gate 'keyboard-only-150' 'keyboard-only.ps1' @('-ScalePercent', '150')
  Invoke-Gate 'review-open-dark-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview', '-AppTheme', 'Dark')
  Invoke-Gate 'review-open-hc-black-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview', '-HighContrast', 'High Contrast Black')
  Invoke-Gate 'review-open-hc-white-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview', '-HighContrast', 'High Contrast White')
  Invoke-Gate 'review-open-hc-1-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview', '-HighContrast', 'High Contrast #1')
  Invoke-Gate 'review-open-hc-2-150' 'default-window.ps1' @('-ScalePercent', '150', '-ExpandReview', '-HighContrast', 'High Contrast #2')
}
if ($failed.Count) { throw "Command Doctor default-window and scale gates failed: $($failed -join ', ')" }
Write-Host 'PASS: default-window gates at 100% on 1024 x 768 and 1920 x 1080, and at 150% on 1920 x 1080, with the PATH review open at each size; the PATH review in the dark theme and in the four high contrast schemes at 100% on 1024 x 768 and at 150% on 1920 x 1080; and the keyboard drive at 150%'
