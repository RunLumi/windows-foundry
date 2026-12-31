<#
Document Change Evidence's text and the colour behind it, in Windows' four high contrast schemes (report only).

At 1920 x 1080 and 100%, the display dpi-scale-gates.ps1 uses for its 100% gates, themes.ps1 -TextBackground opens the app at its
default window size in Light, Dark and each high contrast scheme. The gates of themes.ps1 run as before and must pass. In each
high contrast scheme, on the window image saved after one line is typed into Previous version, it records every element with
text: its box from UI Automation, the colour around its border (Surround), the smallest box around the pixels that differ from
that colour (Ink: the text, and any box behind it), the colour behind the text (Background), the most common colour in the ink
that contrasts with it (Text), and the WCAG contrast ratio between the two. This drive writes text-background.json (every row,
per scheme) and text-background.md (a summary, and every element per scheme), from the themes.json that themes.ps1 writes.

Before the app runs, the drive checks Get-FoundryTextBackground on a synthetic image whose expected values follow from the WCAG
formula (Test-FoundryTextBackgroundSelfTest in tools/uitest/FoundryContrast.psm1). A wrong helper fails the run. The run fails
when the self-test fails, when a themes.ps1 gate fails, or when a high contrast scheme has no measurement. A low ratio or a box
behind text is a finding for the owner, not a failure. themes.ps1 changes the high contrast setting and the app theme and
restores them, and the display mode is restored here. Nothing here changes the app.
With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app is activated through the shell, so it runs
with its package identity. tools/msix-smoke.ps1 -Drive passes it, and msix-package.yml runs this drive on the installed x64 and
ARM64 test packages (its drive input). Without it the drive launches -Exe, as ui-capture does.

Usage: pwsh -File text-background.ps1 -Exe <LocalAiWorkbench.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-SelfTestOnly]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\local-ai-workbench\text-background' } else { Join-Path ([IO.Path]::GetTempPath()) 'document-change-text-background' }),
  [string]$AppUserModelId = '',
  [switch]$SelfTestOnly
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryContrast.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$Exe = (Resolve-Path $Exe).Path
$failed = [Collections.Generic.List[string]]::new()

# 1. The helper on a synthetic image with known values.
$selfTest = Test-FoundryTextBackgroundSelfTest -Path (Join-Path $Out 'self-test.png')
if ($selfTest.Problems.Count) { throw "Text-background self-test failed: $($selfTest.Problems -join '; ')" }
$first = $selfTest.Rows[0]
$second = $selfTest.Rows[1]
Write-Host "Self-test passed: the helper gives $($first.Background) behind $($first.Text) at $($first.Ratio):1 on the box, and $($second.Background) behind $($second.Text) at $($second.Ratio):1 on the window."
if ($SelfTestOnly) { Write-Host 'PASS: self-test only (no app, no display or high contrast change).'; exit 0 }

# 2. Light, Dark and the four high contrast schemes at the default size, 100%, on 1920 x 1080: the themes.ps1 gates, with -TextBackground.
$schemes = @('High Contrast Black', 'High Contrast White', 'High Contrast #1', 'High Contrast #2')
$themesDir = Join-Path $Out 'themes'
Invoke-FoundryAtDisplayScale -Width 1920 -Height 1080 -Percent 100 -ScriptBlock {
  $activation = if ($AppUserModelId) { @('-AppUserModelId', $AppUserModelId) } else { @() }
  & pwsh -NoProfile -File (Join-Path $here 'themes.ps1') -Exe $Exe -Out $themesDir -ScalePercent 100 -TextBackground @activation
  if ($LASTEXITCODE -ne 0) { $failed.Add('themes.ps1 gates') }
}

# 3. The report: every row of each high contrast scheme to text-background.json, a summary and every element to text-background.md.
$report = [ordered]@{}
$themesFile = Join-Path $themesDir 'themes.json'
if (-not (Test-Path -LiteralPath $themesFile)) {
  $failed.Add('no themes.json')
} else {
  $json = Get-Content -LiteralPath $themesFile -Raw | ConvertFrom-Json
  foreach ($scheme in $schemes) {
    $mode = @($json.modes | Where-Object { $_.mode -eq $scheme })
    if ($mode.Count -ne 1) { $failed.Add("$scheme (not in themes.json)"); continue }
    if ($mode[0].PSObject.Properties['textBackgroundError']) { $failed.Add("$scheme ($($mode[0].textBackgroundError))"); continue }
    $rows = @($mode[0].textBackground | Where-Object { $null -ne $_ })
    if ($rows.Count -eq 0) { $failed.Add("$scheme (no text elements measured)"); continue }
    $report[$scheme] = $rows
  }
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.json') -Value ($report | ConvertTo-Json -Depth 8) -Encoding utf8

$md = [Collections.Generic.List[string]]::new()
$md.Add('# Document Change Evidence text and the colour behind it (report only)')
$md.Add('')
$md.Add('1920 x 1080 at 100%, the default window size, on the window image saved after one line is typed into Previous version. For each element with text: Surround is the colour of its box''s border; Ink is the smallest box around the pixels in the element that differ from Surround (the text, and any box behind it); Background is the most common colour inside Ink, the colour the text sits on; Text is the most common colour inside Ink that contrasts with Background; Ratio is their WCAG contrast ratio; Outside is the colour of a 4 px ring around Ink, with its share in Outside share. Known limits: when glyphs cover half of Ink or more, Background reads as the text colour; an element whose border is split between two colours can be wrong.')
$md.Add('')
$md.Add('| Scheme | Elements with text | Lowest ratio (element) | Below 4.5:1 | Below 3:1 | Backgrounds behind text (elements) |')
$md.Add('| --- | ---: | --- | ---: | ---: | --- |')
foreach ($scheme in $report.Keys) {
  $rows = @($report[$scheme])
  $rated = @($rows | Where-Object { $null -ne $_.Ratio })
  $lowest = $rated | Sort-Object -Property Ratio | Select-Object -First 1
  $lowestText = if ($lowest) { "$($lowest.Ratio) ($($lowest.Name -replace '\|', '/'))" } else { 'none' }
  $below45 = @($rated | Where-Object { $_.Ratio -lt 4.5 }).Count
  $below3 = @($rated | Where-Object { $_.Ratio -lt 3 }).Count
  $backgrounds = @($rows | Where-Object { $_.Background } | Group-Object -Property Background | Sort-Object -Property Count -Descending | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
  $md.Add("| $scheme | $($rows.Count) | $lowestText | $below45 | $below3 | $backgrounds |")
}
$md.Add('')
$md.Add('## Every element with text, by scheme')
foreach ($scheme in $report.Keys) {
  $md.Add('')
  $md.Add("### $scheme")
  $md.Add('')
  $md.Add('| Element | Source | Surround | Ink box (px) | Background (share of ink) | Text | Ratio | Outside | Outside share | Text pixels |')
  $md.Add('| --- | --- | --- | --- | --- | --- | ---: | --- | ---: | ---: |')
  foreach ($r in @($report[$scheme])) {
    $md.Add("| $($r.Name -replace '\|', '/') | $($r.Source) | $($r.Surround) | $($r.Left),$($r.Top) to $($r.Right),$($r.Bottom) | $($r.Background) ($($r.BackgroundShare)) | $($r.Text) | $($r.Ratio) | $($r.Outside) | $($r.RingShare) | $($r.TextPixels) |")
  }
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.md') -Value $md -Encoding utf8
$md | ForEach-Object { Write-Host $_ }

if ($failed.Count) { throw "Document Change Evidence text-background gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the self-test passed, the themes.ps1 gates passed in the four high contrast schemes with text measured in each, and the measurements are in text-background.json and text-background.md (the ratios and boxes are findings, not gates).'
