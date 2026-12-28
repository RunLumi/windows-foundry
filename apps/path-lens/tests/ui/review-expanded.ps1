<#
Command Doctor with the PATH review open, at the default window size: on the runner's 1024 x 768 display at 100%, and on a
1920 x 1080 display at 100% and 150% (ROADMAP, Platform). It runs default-window.ps1 -ExpandReview for each mode. That opens
the review as a user does and checks the window as it opens and again after Refresh, and writes review-expanded.json with
each mode's verdict and problems.

This drive is a measurement, not a gate. Exit code 0 means every mode was measured, even when a verdict is "failed": the
verdict says the review does not fit at that size. Exit code 1 means a mode could not be measured (a drive error). The
composite gate (dpi-scale-gates.ps1) does not run it. It becomes a gate once the owner decides the layout (PRODUCT.md).

Usage: pwsh -File review-expanded.ps1 -Exe <PathLens.App.exe> [-Out <folder>]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\path-lens\review-expanded' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-review-expanded' })
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
$Exe = (Resolve-Path $Exe).Path
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$verdicts = [ordered]@{}
$broken = [Collections.Generic.List[string]]::new()

function Invoke-Mode([string]$Name, [string]$ScalePercent) {
  Write-Host "== $Name"
  $folder = Join-Path $Out $Name
  & pwsh -NoProfile -File (Join-Path $here 'default-window.ps1') -Exe $Exe -Out $folder -ScalePercent $ScalePercent -ExpandReview
  $measurement = Join-Path $folder 'default-window.json'
  if (-not (Test-Path -LiteralPath $measurement)) { $broken.Add("${Name}: no measurement file"); return }
  $m = Get-Content -LiteralPath $measurement -Raw | ConvertFrom-Json
  $problems = @($m.problems)
  if ($problems | Where-Object { $_ -like 'drive error*' }) { $broken.Add("${Name}: the drive did not finish: $($problems -join '; ')") }
  $verdicts[$Name] = [ordered]@{ result = $m.result; windowDip = $m.windowDip; pathReviewOpened = $m.pathReviewOpened; problems = $problems }
}

Invoke-FoundryAtDisplayScale -Width 1024 -Height 768 -Percent 100 -ScriptBlock { Invoke-Mode 'review-1024x768-100' '100' }
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 100 -ScriptBlock { Invoke-Mode 'review-1920x1080-100' '100' }
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 150 -ScriptBlock { Invoke-Mode 'review-1920x1080-150' '150' }

$report = [ordered]@{ allMeasured = ($broken.Count -eq 0); modes = $verdicts } | ConvertTo-Json -Depth 6
Set-Content -LiteralPath (Join-Path $Out 'review-expanded.json') -Value $report -Encoding utf8
Write-Host $report
foreach ($name in $verdicts.Keys) { Write-Host "$name : $($verdicts[$name].result), $($verdicts[$name].problems.Count) problem(s)" }
foreach ($b in $broken) { Write-Host "  could not measure: $b" }
if ($broken.Count -gt 0) { exit 1 }
