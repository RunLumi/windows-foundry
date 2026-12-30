<#
Command Doctor's text and the colour behind it, in Windows' four high contrast schemes (report only).

At 1024 x 768 and 100% (the runner's own display), default-window.ps1 -ExpandReview -TextBackground opens the app with the PATH
review closed, then open at the top, then open and scrolled to the bottom. In each of those states it records every element with
text in the window: its box from UI Automation, the colour around its border (Surround), the smallest box around the pixels that
differ from that colour (Ink: the text, and any box behind it), the colour behind the text (Background), the most common colour in
the ink that contrasts with it (Text), and the WCAG contrast ratio between the two. This drive does that for each scheme and
writes text-background.json (every row, per scheme and state) and text-background.md (a summary, and every element per scheme with
the review open at the top).

Before the app runs, the drive checks Get-FoundryTextBackground on a synthetic image whose expected values follow from the WCAG
formula. A wrong helper fails the run. The run then fails only when a gate of default-window.ps1 fails (its layout and colour
checks, which must still pass) or the self-test fails. A low ratio or a box behind text is a finding for the owner, not a failure.
The drive changes the high contrast setting and the display mode, as the drives it calls do, and restores them. Nothing here changes
the app.

Usage: pwsh -File text-background.ps1 -Exe <PathLens.App.exe> [-Out <folder>] [-SelfTestOnly]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\path-lens\text-background' } else { Join-Path ([IO.Path]::GetTempPath()) 'command-doctor-text-background' }),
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

# 1. The helper on a synthetic image: Test-FoundryTextBackgroundSelfTest (tools/uitest/FoundryContrast.psm1) on a black page with
#    a gray box and three element boxes: one on the box, one on the page, and one on the box with its lower two rows on the page
#    (a region, not measured). Expected: gray behind white at 3.95:1, black behind white at 21:1, and the region reported.
#    A wrong helper fails the run.
$selfTest = Test-FoundryTextBackgroundSelfTest -Path (Join-Path $Out 'self-test.png')
if ($selfTest.Problems.Count) { throw "Text-background self-test failed: $($selfTest.Problems -join '; ')" }
$rows = $selfTest.Rows
Write-Host "Self-test passed: the helper gives $($rows[0].Background) behind $($rows[0].Text) at $($rows[0].Ratio):1 on the box, $($rows[1].Background) behind $($rows[1].Text) at $($rows[1].Ratio):1 on the page, and reports a $($rows[2].Region) region ($($rows[2].RegionPixels) px) in the third element, which is not measured."
if ($SelfTestOnly) { Write-Host 'PASS: self-test only (no app, no display or high contrast change).'; exit 0 }

# 2. The four Windows high contrast schemes, at 1024 x 768 and 100%, with the PATH review open (default-window.ps1 checks the
#    layout and the colours of each state, and records the text measurements with -TextBackground).
$schemes = @('High Contrast Black', 'High Contrast White', 'High Contrast #1', 'High Contrast #2')
$folders = @{ 'High Contrast Black' = 'black'; 'High Contrast White' = 'white'; 'High Contrast #1' = '1'; 'High Contrast #2' = '2' }
Invoke-FoundryAtDisplayScale -Width 1024 -Height 768 -Percent 100 -ScriptBlock {
  foreach ($scheme in $schemes) {
    $dir = Join-Path $Out "hc-$($folders[$scheme])-1024x768-100"
    & pwsh -NoProfile -File (Join-Path $here 'default-window.ps1') -Exe $Exe -Out $dir -ScalePercent 100 -ExpandReview -HighContrast $scheme -TextBackground
    if ($LASTEXITCODE -ne 0) { $failed.Add($scheme) }
  }
}

# 3. The report: every row to text-background.json, a summary and every element (review open at the top) to text-background.md.
$report = [ordered]@{}
foreach ($scheme in $schemes) {
  $file = Join-Path (Join-Path $Out "hc-$($folders[$scheme])-1024x768-100") 'default-window.json'
  if (-not (Test-Path -LiteralPath $file)) { $failed.Add("$scheme (no report)"); continue }
  $json = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
  if ($null -eq $json.textBackground) { $failed.Add("$scheme (no text measurements)"); continue }
  $report[$scheme] = $json.textBackground
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.json') -Value ($report | ConvertTo-Json -Depth 8) -Encoding utf8

$md = [Collections.Generic.List[string]]::new()
$md.Add('# Command Doctor text and the colour behind it (report only)')
$md.Add('')
$md.Add('1024 x 768 at 100%, the PATH review closed, open at the top, and open scrolled to the bottom. For each element with text: Surround is the colour of its box''s border; Ink is the smallest box around the pixels in the element that differ from Surround (the text, and any box behind it); Background is the most common colour inside Ink, the colour the text sits on; Text is the most common colour inside Ink that contrasts with Background; Ratio is their WCAG contrast ratio; Outside is the colour of a 4 px ring around Ink, with its share in Outside share. Known limits: when glyphs cover half of Ink or more, Background reads as the text colour; an element whose border is split between two colours can be wrong.')
$md.Add('')
$md.Add('| Scheme | State | Elements with text | Lowest ratio (element) | Below 4.5:1 | Below 3:1 | Backgrounds behind text (elements) |')
$md.Add('| --- | --- | ---: | --- | ---: | ---: | --- |')
foreach ($scheme in $report.Keys) {
  foreach ($state in $report[$scheme].PSObject.Properties) {
    $rows = @($state.Value)
    $rated = @($rows | Where-Object { $null -ne $_.Ratio })
    $lowest = $rated | Sort-Object -Property Ratio | Select-Object -First 1
    $lowestText = if ($lowest) { "$($lowest.Ratio) ($($lowest.Name -replace '\|', '/'))" } else { 'none' }
    $below45 = @($rated | Where-Object { $_.Ratio -lt 4.5 }).Count
    $below3 = @($rated | Where-Object { $_.Ratio -lt 3 }).Count
    $backgrounds = @($rows | Where-Object { $_.Background } | Group-Object -Property Background | Sort-Object -Property Count -Descending | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
    $md.Add("| $scheme | $($state.Name) | $($rows.Count) | $lowestText | $below45 | $below3 | $backgrounds |")
  }
}
$md.Add('')
$md.Add('## Every element with text, review open at the top')
foreach ($scheme in $report.Keys) {
  $top = $report[$scheme].PSObject.Properties['review open, page at the top']
  if ($null -eq $top) { continue }
  $md.Add('')
  $md.Add("### $scheme")
  $md.Add('')
  $md.Add('| Element | Surround | Ink box (px) | Background (share of ink) | Text | Ratio | Outside | Outside share | Text pixels |')
  $md.Add('| --- | --- | --- | --- | --- | ---: | --- | ---: | ---: |')
  foreach ($r in @($top.Value)) {
    $md.Add("| $($r.Name -replace '\|', '/') | $($r.Surround) | $($r.Left),$($r.Top) to $($r.Right),$($r.Bottom) | $($r.Background) ($($r.BackgroundShare)) | $($r.Text) | $($r.Ratio) | $($r.Outside) | $($r.RingShare) | $($r.TextPixels) |")
  }
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.md') -Value $md -Encoding utf8
$md | ForEach-Object { Write-Host $_ }

if ($failed.Count) { throw "Command Doctor text-background gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the self-test passed, the default-window gates passed in all four high contrast schemes, and the text measurements are in text-background.json and text-background.md (the ratios are findings, not gates).'
