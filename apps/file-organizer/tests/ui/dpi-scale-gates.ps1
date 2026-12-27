<#
Release checklist item 4 (docs/releases/file-organizer.md) at 150% scale, in one drive for the UI capture workflow. The
workflow runs one drive per dispatch, so this script runs the six 150% gates in order, each in its own folder under
-Out, and fails if any of them fails. They share one display change: the primary display at 1920 x 1080, the largest mode
the runner lists that allows 150%, with the scale at 150% for the whole run. Both are restored afterwards, even on failure.
  long-labels   the confirm form with long localized labels in seven languages, at 720 x 670 DIPs (dpi-scale.ps1's gate,
                with the same arguments)
  long-labels-683 the same seven languages at 683 x 670 DIPs, half of a 1366 px laptop screen (long-labels-locales.ps1
                  -Widths 683 -Height 670 -ScalePercent 150)
  themes        light, dark and the four high contrast schemes, at 720 x 670 DIPs (themes.ps1 -ScalePercent 150)
  keyboard-only the keyboard-only core task, maximized (keyboard-only.ps1 -ScalePercent 150)
  narrow-window the 683 and 500 DIPs windows with the overflow menu, 670 DIPs high (narrow-window.ps1 -ScalePercent 150 -Height 670)
  layout-rtl-cjk the confirm form (720, 683 and 1024 DIPs wide) and the main window in ar-SA, he-IL, ja-JP, ko-KR, zh-CN and
                 zh-TW, 670 DIPs high (layout-rtl-cjk.ps1 -ScalePercent 150 -FormHeight 670 -WideHeight 670)
Every gate runs even when an earlier one fails. 200% is not gated here: the runner's largest mode allows 175% at most.

Usage: pwsh -File dpi-scale-gates.ps1 -Exe <FileOrganizer.App.exe> [-Out <folder>]
Exit code 0 means every gate passed; each gate writes its own summary under -Out.
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\file-organizer\dpi-scale-gates' } else { Join-Path ([IO.Path]::GetTempPath()) 'invoice-dpi-scale-gates' })
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $Out | Out-Null

# The scale is already 150% inside the block, so each gate's own scale change is a no-op for it. The long-labels gate calls
# long-labels-locales.ps1 directly (not dpi-scale.ps1), so the display is changed once.
$gates = @(
  @{ Name = 'long-labels'; Script = 'long-labels-locales.ps1'; Args = @('-Widths', '720', '-Height', '670', '-ScalePercent', '150') }
  @{ Name = 'long-labels-683'; Script = 'long-labels-locales.ps1'; Args = @('-Widths', '683', '-Height', '670', '-ScalePercent', '150') }
  @{ Name = 'themes'; Script = 'themes.ps1'; Args = @('-ScalePercent', '150', '-Width', '720', '-Height', '670') }
  @{ Name = 'keyboard-only'; Script = 'keyboard-only.ps1'; Args = @('-ScalePercent', '150') }
  @{ Name = 'narrow-window'; Script = 'narrow-window.ps1'; Args = @('-ScalePercent', '150', '-Height', '670') }
  @{ Name = 'layout-rtl-cjk'; Script = 'layout-rtl-cjk.ps1'; Args = @('-ScalePercent', '150', '-FormHeight', '670', '-WideHeight', '670') }
)
$failed = [Collections.Generic.List[string]]::new()
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 150 -ScriptBlock {
  foreach ($gate in $gates) {
    Write-Host "== $($gate.Name) at 150%"
    & pwsh -NoProfile -File (Join-Path $here $gate.Script) -Exe $Exe -Out (Join-Path $Out $gate.Name) @($gate.Args)
    if ($LASTEXITCODE -ne 0) { $failed.Add($gate.Name) }
  }
}
if ($failed.Count) { throw "150% gates failed: $($failed -join ', ')" }
Write-Host "PASS: 150% gates on a 1920 x 1080 display ($(($gates | ForEach-Object { $_.Name }) -join ', '))"