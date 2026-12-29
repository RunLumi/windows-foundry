<#
Port Doctor keyboard-only core task at 100% and 150% scale on a 1920 x 1080 display, for the UI capture workflow. The
workflow runs one drive per dispatch, so this script runs the gates in order, each in its own folder under -Out, and fails
if any gate fails:
  keyboard-only-100  the keyboard-only drive (keyboard-only.ps1) on a 1920 x 1080 display at 100%
  keyboard-only-150  the same drive at 150% (keyboard-only.ps1 -ScalePercent 150); the launch capture must be drawn at 144 dpi
The display mode and the scale are changed for each block and restored afterwards, even when a gate fails. Every gate runs
even when an earlier one fails. Exit code 0 means every gate passed. 200% is not measured: the runner cannot set it.

Usage: pwsh -File dpi-scale-gates.ps1 -Exe <PortLens.App.exe> [-Out <folder>]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\port-lens\dpi-scale-gates' } else { Join-Path ([IO.Path]::GetTempPath()) 'port-doctor-dpi-scale-gates' })
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$failed = [Collections.Generic.List[string]]::new()

function Invoke-Gate([string]$Name, [string[]]$Arguments) {
  Write-Host "== $Name"
  & pwsh -NoProfile -File (Join-Path $here 'keyboard-only.ps1') -Exe $Exe -Out (Join-Path $Out $Name) @Arguments
  if ($LASTEXITCODE -ne 0) { $failed.Add($Name) }
}

Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 100 -ScriptBlock {
  Invoke-Gate 'keyboard-only-100' @('-ScalePercent', '100')
}
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 150 -ScriptBlock {
  Invoke-Gate 'keyboard-only-150' @('-ScalePercent', '150')
}
if ($failed.Count) { throw "Port Doctor keyboard-only gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the keyboard-only core task at 100% and at 150% scale on a 1920 x 1080 display'
