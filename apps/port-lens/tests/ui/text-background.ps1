<#
Port Doctor's text and the colour behind it, in Windows' four high contrast schemes (report only).

In each scheme, at 100% on 1024 x 768 and at 150% on 1920 x 1080, the app opens maximized and three states are saved and
measured. The core task is driven through UI Automation invoke patterns, not key presses (keyboard-only.ps1 and
theme-gates.ps1 cover the keys):
  launch          the endpoint list empty and Diagnose disabled
  after Refresh   the endpoint list read and Diagnose enabled
  after Diagnose  the verdict and the report on the page
In each state every element with text (Get-FoundryTextElements) is measured with Get-FoundryTextBackground
(tools/uitest/FoundryContrast.psm1): Surround is the colour around its border, Ink the smallest box around the pixels that
differ from it, Background the colour behind the text, Text the text colour, Ratio the WCAG contrast between the two, and
Region a box or page area behind the text, in which case the element is not measured.
The drive writes text-background.json (every row, per gate and state) and text-background.md (a summary per gate and state,
and every element with a region or a ratio below 4.5:1).

Before the app runs, the drive checks the helper on a synthetic image whose expected values follow from the WCAG formula
(Test-FoundryTextBackgroundSelfTest). A wrong helper fails the run. A gate fails when a scheme does not apply, the app does
not run at the requested scale, a state does not appear (Refresh does not read the list, or Diagnose gives no verdict), or a
state has no element with text. A low ratio or a box behind text is a finding for the owner, not a failure.

The drive changes the high contrast setting and the display mode, and restores both. Nothing here changes the app. Both
settings are per user, so the script refuses to run outside GitHub Actions unless -AllowSystemChanges is given.
ui-capture.yml runs it with -Exe (the drive input is apps/port-lens/tests/ui/text-background.ps1).
With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the same gates run against the installed app. tools/msix-smoke.ps1 -Drive passes it, and msix-package.yml runs this drive on the installed x64 and ARM64 test packages (its drive input).

Usage: pwsh -File text-background.ps1 -Exe <PortLens.App.exe> [-AppUserModelId <PackageFamilyName>!App] [-Out <folder>] [-AllowSystemChanges] [-SelfTestOnly]
#>
param(
  [Parameter(Mandatory)][string]$Exe,
  [string]$AppUserModelId = '',
  [string]$Out = $(if ($env:GITHUB_WORKSPACE) { Join-Path $env:GITHUB_WORKSPACE 'ui-capture\port-lens\text-background' } else { Join-Path ([IO.Path]::GetTempPath()) 'port-doctor-text-background' }),
  [switch]$AllowSystemChanges,
  [switch]$SelfTestOnly
)
$ErrorActionPreference = 'Stop'
if (-not $SelfTestOnly -and -not $env:GITHUB_ACTIONS -and -not $AllowSystemChanges) { throw 'This drive changes the Windows high contrast setting and the display mode. Run it on GitHub Actions, or pass -AllowSystemChanges.' }
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..\..\..')).Path
Import-Module (Join-Path $repo 'tools\uitest\FoundryUi.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryDisplay.psm1') -Force
Import-Module (Join-Path $repo 'tools\uitest\FoundryContrast.psm1') -Force
New-Item -ItemType Directory -Force -Path $Out | Out-Null
$failed = [Collections.Generic.List[string]]::new()
$report = [ordered]@{ appUserModelId = $AppUserModelId; gates = [ordered]@{} }
# The Windows high contrast schemes by the name Windows shows, and their theme files (in %WINDIR%\Resources\Ease of Access Themes).
$themeFiles = @{ 'High Contrast Black' = 'hcblack.theme'; 'High Contrast White' = 'hcwhite.theme'; 'High Contrast #1' = 'hc1.theme'; 'High Contrast #2' = 'hc2.theme' }
$folderNames = @{ 'High Contrast Black' = 'black'; 'High Contrast White' = 'white'; 'High Contrast #1' = '1'; 'High Contrast #2' = '2' }
$schemes = @('High Contrast Black', 'High Contrast White', 'High Contrast #1', 'High Contrast #2')
$displays = @(@{ Width = 1024; Height = 768; Percent = 100 }, @{ Width = 1920; Height = 1080; Percent = 150 })
$stateNames = @('launch', 'after Refresh', 'after Diagnose')

# 1. The helper on a synthetic image (Test-FoundryTextBackgroundSelfTest in tools/uitest/FoundryContrast.psm1).
$selfTest = Test-FoundryTextBackgroundSelfTest -Path (Join-Path $Out 'self-test.png')
if ($selfTest.Problems.Count) { throw "Text-background self-test failed: $($selfTest.Problems -join '; ')" }
Write-Host "Self-test passed: the helper gives $($selfTest.Rows[0].Background) behind $($selfTest.Rows[0].Text) at $($selfTest.Rows[0].Ratio):1 on the box, and reports a $($selfTest.Rows[2].Region) region ($($selfTest.Rows[2].RegionPixels) px) that it does not measure."
if ($SelfTestOnly) { Write-Host 'PASS: self-test only (no app, no display or high contrast change).'; exit 0 }
$Exe = (Resolve-Path $Exe).Path

function Get-TextState($App, [string]$Dir, [string]$FileName) {
  # One state of the window: its image, and each element with text measured against the colour behind it (report only).
  $shot = Save-FoundryWindowImage $App (Join-Path $Dir $FileName)
  $frame = Get-FoundryWindowFrame -App $App
  $texts = @(Get-FoundryTextElements -App $App -Window $frame)
  $rows = @(Get-FoundryTextBackground -Path $shot.Path -Width $shot.Width -Height $shot.Height -Texts $texts)
  [pscustomobject]@{ Dpi = $shot.Dpi; Elements = $texts.Count; Rows = $rows }
}

function Wait-StatusText($App, [string]$Pattern, [int]$TimeoutMs = 20000) {
  # Waits until the status line matches the pattern and returns its value (the last value read when it never matches).
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $text = Get-FoundryValue $App 'Status'
    if ($text -match $Pattern) { return $text }
    Start-Sleep -Milliseconds 250
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $text
}

function Wait-ButtonEnabled($App, [string]$Id, [int]$TimeoutMs = 20000) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    if ((Find-FoundryElement $App $Id).Current.IsEnabled) { return $true }
    Start-Sleep -Milliseconds 250
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  return $false
}

function Invoke-TextGate([string]$SchemeName, $Display) {
  $name = "hc-$($folderNames[$SchemeName])-$($Display.Width)x$($Display.Height)-$($Display.Percent)"
  $dir = Join-Path $Out $name
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $problems = [Collections.Generic.List[string]]::new()
  $gate = [ordered]@{ scheme = $SchemeName; display = "$($Display.Width) x $($Display.Height) at $($Display.Percent)%" }
  $states = [ordered]@{}
  $elements = [ordered]@{}
  $hcBefore = Get-FoundryHighContrast
  $hcRegistryBefore = Get-FoundryHighContrastRegistry
  $hcChanged = $false
  $app = $null
  try {
    $hcChanged = $true
    $schemeResult = Set-FoundryHighContrastScheme -Scheme $SchemeName -ThemeFile $themeFiles[$SchemeName]
    $gate['schemeApplied'] = [bool]$schemeResult.Applied
    if (-not $schemeResult.Applied) { $problems.Add(('{0}: the scheme did not apply; its window and window text are #{1:X6} and #{2:X6}, and its theme file lists #{3:X6} and #{4:X6}' -f $SchemeName, $schemeResult.Window, $schemeResult.WindowText, $schemeResult.ExpectedWindow, $schemeResult.ExpectedWindowText)) }
    $app = Start-FoundryApp -Exe $Exe -AppUserModelId $AppUserModelId
    Maximize-FoundryWindow -App $app
    Assert-FoundryForeground -App $app
    Start-Sleep -Milliseconds 800   # the first layout pass
    $expectedDpi = [int](96 * $Display.Percent / 100)
    $launch = Get-TextState $app $dir 'launch.png'
    $gate['dpi'] = $launch.Dpi
    if ($launch.Dpi -ne $expectedDpi) { $problems.Add("the app reports $($launch.Dpi) dpi, not $expectedDpi for a $($Display.Percent)% display") }
    $states['launch'] = $launch.Rows
    $elements['launch'] = $launch.Elements

    Invoke-FoundryButton $app 'Refresh'
    $status = Wait-StatusText $app 'endpoints and .* in last snapshot'
    if ($status -notmatch 'endpoints and .* in last snapshot') { $problems.Add("after Refresh the status line says: $status") }
    if (-not (Wait-ButtonEnabled $app 'Diagnose')) { $problems.Add('Diagnose is still disabled after Refresh') }
    Start-Sleep -Milliseconds 500
    $afterRefresh = Get-TextState $app $dir 'after-refresh.png'
    $states['after Refresh'] = $afterRefresh.Rows
    $elements['after Refresh'] = $afterRefresh.Elements

    Invoke-FoundryButton $app 'Diagnose'
    $status = Wait-StatusText $app '^Verdict: '
    if ($status -notmatch '^Verdict: ') { $problems.Add("after Diagnose the status line says: $status") }
    Start-Sleep -Milliseconds 500
    $afterDiagnose = Get-TextState $app $dir 'after-diagnose.png'
    $states['after Diagnose'] = $afterDiagnose.Rows
    $elements['after Diagnose'] = $afterDiagnose.Elements
    foreach ($s in $stateNames) { if ($elements[$s] -eq 0) { $problems.Add("no element with text in the state '$s'") } }
  } catch {
    $problems.Add("drive error: $($_.Exception.Message)")
  } finally {
    if ($app) { Stop-FoundryApp -App $app }
    if ($hcChanged) {
      try { Restore-FoundryHighContrast -On $hcBefore -Registry $hcRegistryBefore } catch { $problems.Add("the high contrast setting could not be restored: $($_.Exception.Message)") }
      Start-Sleep -Seconds 5   # let Windows finish applying the restored theme before the next gate
    }
  }
  $gate['states'] = $states
  $gate['elements'] = $elements
  $gate['problems'] = @($problems)
  $gate['result'] = if ($problems.Count -eq 0) { 'passed' } else { 'failed' }
  $report.gates[$name] = $gate
  Write-Host "== $name : $($gate['result']) ($($problems.Count) problems; $($states.Count) states measured)"
  foreach ($p in $problems) { Write-Host "   problem: $p" }
  if ($problems.Count) { $failed.Add($name) }
}

foreach ($display in $displays) {
  Invoke-FoundryAtDisplayScale -Width $display.Width -Height $display.Height -Percent $display.Percent -ScriptBlock {
    foreach ($scheme in $schemes) { Invoke-TextGate $scheme $display }
  }
}

# 2. The report: every row to text-background.json, and a summary to text-background.md.
Set-Content -LiteralPath (Join-Path $Out 'text-background.json') -Value ($report | ConvertTo-Json -Depth 10) -Encoding utf8
$md = [Collections.Generic.List[string]]::new()
$md.Add('# Port Doctor text and the colour behind it (report only)')
$md.Add('')
$md.Add('The maximized window in the four high contrast schemes, at 100% on 1024 x 768 and at 150% on 1920 x 1080, in three states. For each element with text: Background is the colour the text sits on (the most common colour inside its Ink box); Text is the most common colour that contrasts with it; Ratio is their WCAG contrast. An element with a Region (a colour other than the background that fills a box behind the text) is not measured: Text and Ratio are empty.')
$md.Add('')
$md.Add('| Gate | State | Elements | Measured | Lowest ratio (element) | Below 4.5:1 | Below 3:1 | With a region | Backgrounds behind text |')
$md.Add('| --- | --- | ---: | ---: | --- | ---: | ---: | ---: | --- |')
foreach ($gateName in $report.gates.Keys) {
  $gate = $report.gates[$gateName]
  foreach ($stateName in $stateNames) {
    if (-not $gate['states'].Contains($stateName)) { continue }
    $rows = @($gate['states'][$stateName])
    $rated = @($rows | Where-Object { $null -ne $_.Ratio })
    $lowest = $rated | Sort-Object -Property Ratio | Select-Object -First 1
    $lowestText = if ($lowest) { "$($lowest.Ratio) ($($lowest.Name -replace '\|', '/'))" } else { 'none' }
    $below45 = @($rated | Where-Object { $_.Ratio -lt 4.5 }).Count
    $below3 = @($rated | Where-Object { $_.Ratio -lt 3 }).Count
    $regions = @($rows | Where-Object { $_.Region }).Count
    $backgrounds = @($rows | Where-Object { $_.Background } | Group-Object -Property Background | Sort-Object -Property Count -Descending | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
    $md.Add("| $gateName | $stateName | $($gate['elements'][$stateName]) | $($rated.Count) | $lowestText | $below45 | $below3 | $regions | $backgrounds |")
  }
}
$md.Add('')
$md.Add('## Elements with a region or a ratio below 4.5:1')
$md.Add('')
$md.Add('| Gate | State | Element | Background | Region | Text | Ratio |')
$md.Add('| --- | --- | --- | --- | --- | --- | ---: |')
foreach ($gateName in $report.gates.Keys) {
  foreach ($stateName in $stateNames) {
    if (-not $report.gates[$gateName]['states'].Contains($stateName)) { continue }
    foreach ($r in @($report.gates[$gateName]['states'][$stateName] | Where-Object { $_.Region -or ($null -ne $_.Ratio -and $_.Ratio -lt 4.5) })) {
      $md.Add("| $gateName | $stateName | $($r.Name -replace '\|', '/') | $($r.Background) | $($r.Region) | $($r.Text) | $($r.Ratio) |")
    }
  }
}
Set-Content -LiteralPath (Join-Path $Out 'text-background.md') -Value $md -Encoding utf8
$md | ForEach-Object { Write-Host $_ }
if ($failed.Count) { throw "Port Doctor text-background gates failed: $($failed -join ', ')" }
Write-Host 'PASS: the self-test passed, and the core task reached each state in all four high contrast schemes, at 100% on 1024 x 768 and at 150% on 1920 x 1080. The text measurements are in text-background.json and text-background.md (the ratios are findings, not gates).'
