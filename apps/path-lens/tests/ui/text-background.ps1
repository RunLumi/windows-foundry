<#
Command Doctor's text and the colour around it, in Windows' four high contrast schemes (report only).

At 1024 x 768 and 100% (the runner's own display), default-window.ps1 -ExpandReview -TextBackground opens the app with the PATH
review closed, then open at the top, then open and scrolled to the bottom. In each of those states it records every text element
of the window: its bounds, the colour around it, the most common colour inside it that contrasts with that colour, and the WCAG
contrast ratio between the two. This drive does that for each scheme and writes text-background.json (every row, per scheme and
state) and text-background.md (a summary, and the text elements that sit on a box of their own).

Before the app runs, the drive checks Get-FoundryTextBackground on a synthetic image whose expected values follow from the WCAG
formula. A wrong helper fails the run. The run then fails only when a gate of default-window.ps1 fails (its layout and colour
checks, which must still pass). A low ratio or text on a box is a finding for the owner, not a failure. The drive changes the
high contrast setting and the display mode, as the drives it calls do, and restores them. Nothing here changes the app.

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

# 1. The helper on a synthetic image: a black window, a gray box (10..110 x 10..60), and two text lines (30..89 x 30..39 on the
#    box, 30..89 x 80..89 on the window), each with a 40 x 4 white stroke inside it. Expected: the line on the box has gray
#    #808080 behind white text at 3.95:1 (on a box); the line on the window has black behind white text at 21:1 (not on a box).
Add-Type -AssemblyName System.Drawing
$png = Join-Path $Out 'self-test.png'
$bmp = [Drawing.Bitmap]::new(200, 100, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($bmp)
try {
  $g.Clear([Drawing.Color]::Black)
  $gray = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(128, 128, 128))
  $white = [Drawing.SolidBrush]::new([Drawing.Color]::White)
  $g.FillRectangle($gray, 10, 10, 100, 50)
  $g.FillRectangle($white, 40, 33, 40, 4)
  $g.FillRectangle($white, 40, 83, 40, 4)
  $bmp.Save($png, [Drawing.Imaging.ImageFormat]::Png)
} finally { $g.Dispose(); $bmp.Dispose() }
$rows = @(Get-FoundryTextBackground -Path $png -Width 200 -Height 100 -WindowColour 0 -Texts @(
  [pscustomobject]@{ Name = 'on box'; Left = 30; Top = 30; Right = 90; Bottom = 40 }
  [pscustomobject]@{ Name = 'on window'; Left = 30; Top = 80; Right = 90; Bottom = 90 }
))
$expect = @(
  @{ Background = '#808080'; Text = '#FFFFFF'; Ratio = 3.95; Box = $true; TextPixels = 160 }
  @{ Background = '#000000'; Text = '#FFFFFF'; Ratio = 21; Box = $false; TextPixels = 160 }
)
$selfProblems = [Collections.Generic.List[string]]::new()
if ($rows.Count -ne $expect.Count) { $selfProblems.Add("expected $($expect.Count) rows, got $($rows.Count)") }
for ($i = 0; $i -lt [math]::Min($rows.Count, $expect.Count); $i++) {
  foreach ($key in 'Background', 'Text', 'Ratio', 'Box', 'TextPixels') {
    if ($rows[$i].$key -ne $expect[$i][$key]) { $selfProblems.Add("'$($rows[$i].Name)': $key is $($rows[$i].$key), expected $($expect[$i][$key])") }
  }
}
if ($selfProblems.Count) { throw "Text-background self-test failed: $($selfProblems -join '; ')" }
Write-Host "Self-test passed: the helper gives $($rows[0].Background) with $($rows[0].Text) at $($rows[0].Ratio):1 on a box, and $($rows[1].Background) with $($rows[1].Text) at $($rows[1].Ratio):1 off it."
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

# 3. The report: every row to text-background.json, a summary and the boxed text elements to text-background.md.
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
$md.Add('# Command Doctor text on its background (report only)')
$md.Add('')
$md.Add('1024 x 768 at 100%, the PATH review closed, open at the top, and open scrolled to the bottom. Each text line (from UI Automation''s text pattern) is measured inside its box: Background is the most common colour there, the colour the text sits on, and Text is the most common colour that contrasts with it. Outside is the colour of a 4 px ring around the line, with its share in RingShare. Ratio is the WCAG contrast ratio of Text on Background. Box is true when Background is not the window''s own colour. Source ''element'' means UI Automation gave no text lines, so the element''s own box was used; such a box can be much wider than its text and its numbers are not reliable.')
$md.Add('')
$md.Add('| Scheme | State | Text lines | Element boxes (not tight) | On a box of their own | Lowest ratio (text) | Below 4.5:1 | Below 3:1 |')
$md.Add('| --- | --- | ---: | ---: | ---: | --- | ---: | ---: |')
foreach ($scheme in $report.Keys) {
  foreach ($state in $report[$scheme].PSObject.Properties) {
    $rows = @($state.Value)
    $rated = @($rows | Where-Object { $null -ne $_.Ratio })
    $boxed = @($rows | Where-Object { $_.Box -eq $true })
    $lowest = $rated | Sort-Object -Property Ratio | Select-Object -First 1
    $lowestText = if ($lowest) { "$($lowest.Ratio) ($($lowest.Name -replace '\|', '/'))" } else { 'none' }
    $below45 = @($rated | Where-Object { $_.Ratio -lt 4.5 }).Count
    $below3 = @($rated | Where-Object { $_.Ratio -lt 3 }).Count
    $elementBoxes = @($rows | Where-Object { $_.Source -eq 'element' }).Count
    $md.Add("| $scheme | $($state.Name) | $($rows.Count) | $elementBoxes | $($boxed.Count) | $lowestText | $below45 | $below3 |")
  }
}
$md.Add('')
$md.Add('## Text elements on a box of their own, with the review open at the top')
foreach ($scheme in $report.Keys) {
  $top = $report[$scheme].PSObject.Properties['review open, page at the top']
  if ($null -eq $top) { continue }
  $boxed = @($top.Value | Where-Object { $_.Box -eq $true })
  $md.Add('')
  $md.Add("### $scheme")
  $md.Add('')
  $md.Add('| Text line | Source | Background (share of line) | Text colour | Ratio | Outside | Outside share | Text pixels |')
  $md.Add('| --- | --- | --- | --- | ---: | --- | ---: | ---: |')
  foreach ($r in $boxed) {
    $md.Add("| $($r.Name -replace '\|', '/') | $($r.Source) | $($r.Background) ($($r.BackgroundShare)) | $($r.Text) | $($r.Ratio) | $($r.Outside) | $($r.RingShare) | $($r.TextPixels) |")
  }
  if ($boxed.Count -eq 0) { $md.Add('| none | | | | | | | |') }
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.md') -Value $md -Encoding utf8
$md | ForEach-Object { Write-Host $_ }

if ($failed.Count) { throw "Command Doctor text-background gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the self-test passed, the default-window gates passed in all four high contrast schemes, and the text measurements are in text-background.json and text-background.md (the ratios are findings, not gates).'
