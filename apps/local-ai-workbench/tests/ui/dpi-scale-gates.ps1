<#
Document Change Evidence at 100% and 150% scale, for the UI capture workflow (ROADMAP, Platform: fields are cut off at the
default window size, seen at 150%). The workflow runs one drive per dispatch, so this script runs the gates in order, each
in its own folder under -Out, and fails if any gate fails:
  default-window-100  the default window size at 100% (default-window.ps1; the runner's own scale, no display change)
  themes-100          light, dark and the four high contrast schemes at the default size, at 100% (themes.ps1)
  default-window-150  the default window size at 150% (default-window.ps1 -ScalePercent 150)
  keyboard-only-150   the keyboard-only core task, maximized, at 150% (keyboard-only.ps1 -ScalePercent 150)
  themes-150          light, dark and the four high contrast schemes at the default size, at 150% (themes.ps1 -ScalePercent 150)
The 100% and 150% gates each run on a 1920 x 1080 display: the mode is changed for the block and restored afterwards,
even when a gate fails. Every gate runs even when an earlier one fails. Exit code 0 means every gate passed.

With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package; tools/msix-smoke.ps1 -Drive passes it) every gate
activates the installed app through the shell instead of starting -Exe.

Usage: pwsh -File dpi-scale-gates.ps1 -Exe <LocalAiWorkbench.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\local-ai-workbench\dpi-scale-gates' } else { Join-Path ([IO.Path]::GetTempPath()) 'document-change-dpi-scale-gates' }),
  [string]$AppUserModelId = ''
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
  $activation = if ($AppUserModelId) { @('-AppUserModelId', $AppUserModelId) } else { @() }
  & pwsh -NoProfile -File (Join-Path $here $Script) -Exe $Exe -Out (Join-Path $Out $Name) @Arguments @activation
  if ($LASTEXITCODE -ne 0) { $failed.Add($Name) }
}

Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 100 -ScriptBlock {
  Invoke-Gate 'default-window-100' 'default-window.ps1' @('-ScalePercent', '100')
  Invoke-Gate 'themes-100' 'themes.ps1' @('-ScalePercent', '100')
}
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 150 -ScriptBlock {
  Invoke-Gate 'default-window-150' 'default-window.ps1' @('-ScalePercent', '150')
  Invoke-Gate 'keyboard-only-150' 'keyboard-only.ps1' @('-ScalePercent', '150')
  Invoke-Gate 'themes-150' 'themes.ps1' @('-ScalePercent', '150')
}
if ($failed.Count) { throw "Document Change Evidence scale gates failed: $($failed -join ', ')" }
Write-Host 'PASS: scale gates at 100% and 150% on a 1920 x 1080 display (default-window-100, themes-100, default-window-150, keyboard-only-150, themes-150)'
