# Windows high contrast and colour checks for UI drives: switch a high contrast scheme on and off, read the system colours
# it sets, and test a window image against them (off-palette pixels, filled areas, median luminance).
# Import with: Import-Module (Join-Path $repo 'tools/uitest/FoundryContrast.psm1') -Force
# Pair it with FoundryUi.psm1 (Save-FoundryWindowImage writes the PNG these functions read) and FoundryDisplay.psm1.
# file-organizer's tests/ui/themes.ps1 keeps its own copy of these helpers; move it here when that drive is next changed.
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Drawing

if (-not ('FoundryContrast.Native' -as [type])) {
  Add-Type -Namespace FoundryContrast -Name Native -ReferencedAssemblies System.Collections -MemberDefinition @'
[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct HIGHCONTRAST { public uint cbSize; public uint dwFlags; public IntPtr lpszDefaultScheme; }
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
static extern bool SystemParametersInfo(uint action, uint param, ref HIGHCONTRAST value, uint winIni);
[DllImport("user32.dll")] public static extern uint GetSysColor(int index);
const uint SPI_GETHIGHCONTRAST = 0x42, SPI_SETHIGHCONTRAST = 0x43, HCF_HIGHCONTRASTON = 1, SPIF_SENDCHANGE = 2;

public static bool IsHighContrast() {
  var hc = new HIGHCONTRAST { cbSize = (uint)Marshal.SizeOf(typeof(HIGHCONTRAST)) };
  if (!SystemParametersInfo(SPI_GETHIGHCONTRAST, hc.cbSize, ref hc, 0)) throw new InvalidOperationException("SystemParametersInfo failed: " + Marshal.GetLastWin32Error());
  return (hc.dwFlags & HCF_HIGHCONTRASTON) != 0;
}
public static void SetHighContrast(bool on, string scheme) {
  var hc = new HIGHCONTRAST { cbSize = (uint)Marshal.SizeOf(typeof(HIGHCONTRAST)) };
  if (!SystemParametersInfo(SPI_GETHIGHCONTRAST, hc.cbSize, ref hc, 0)) throw new InvalidOperationException("SystemParametersInfo failed: " + Marshal.GetLastWin32Error());
  IntPtr name = on && scheme != null ? Marshal.StringToHGlobalUni(scheme) : IntPtr.Zero;
  try {
    hc.dwFlags = on ? (hc.dwFlags | HCF_HIGHCONTRASTON) : (hc.dwFlags & ~HCF_HIGHCONTRASTON);
    if (name != IntPtr.Zero) hc.lpszDefaultScheme = name;
    if (!SystemParametersInfo(SPI_SETHIGHCONTRAST, hc.cbSize, ref hc, SPIF_SENDCHANGE)) throw new InvalidOperationException("SystemParametersInfo failed: " + Marshal.GetLastWin32Error());
  } finally { if (name != IntPtr.Zero) Marshal.FreeHGlobal(name); }
}

static int Px(byte[] p, int i) { return (p[i + 2] << 16) | (p[i + 1] << 8) | p[i]; }   // BGRA -> 0xRRGGBB

// Distance from colour c to the segment a..b in RGB space.
static double SegmentDistance(int c, int a, int b) {
  double cr = c >> 16 & 255, cg = c >> 8 & 255, cb = c & 255, ar = a >> 16 & 255, ag = a >> 8 & 255, ab = a & 255;
  double dr = (b >> 16 & 255) - ar, dg = (b >> 8 & 255) - ag, db = (b & 255) - ab;
  double len = dr * dr + dg * dg + db * db, t = 0;
  if (len > 0) t = Math.Max(0, Math.Min(1, ((cr - ar) * dr + (cg - ag) * dg + (cb - ab) * db) / len));
  double er = cr - (ar + t * dr), eg = cg - (ag + t * dg), eb = cb - (ab + t * db);
  return Math.Sqrt(er * er + eg * eg + eb * eb);
}

// Median relative luminance (0..1) of an image. p holds BGRA pixels, 4 bytes each, read by Read-FoundryPixels.
public static double MedianLuminance(byte[] p) {
  int n = p.Length / 4;
  var hist = new int[256];
  for (int i = 0; i < n * 4; i += 4) hist[(int)Math.Round(0.2126 * p[i + 2] + 0.7152 * p[i + 1] + 0.0722 * p[i])]++;
  int seen = 0;
  for (int v = 0; v < 256; v++) { seen += hist[v]; if (seen * 2 >= n) return v / 255.0; }
  return 1;
}

// Filled areas in a colour that is not a palette colour itself (within tolerance). A pixel is in a filled area when
// its 3x3 neighbourhood is one colour; anti-aliased text edges never are, a painted background or tint always is.
// Returns the share of such pixels in the image and the most common colours.
public static object[] FilledOffPalette(byte[] p, int width, int[] palette, double tolerance) {
  int n = p.Length / 4, height = n / width, filled = 0;
  var verdict = new System.Collections.Generic.Dictionary<int, bool>();
  var off = new System.Collections.Generic.Dictionary<int, int>();
  for (int y = 1; y < height - 1; y++)
    for (int x = 1; x < width - 1; x++) {
      int c = Px(p, (y * width + x) * 4);
      bool same = true;
      for (int dy = -1; dy <= 1 && same; dy++)
        for (int dx = -1; dx <= 1 && same; dx++) same = Px(p, ((y + dy) * width + x + dx) * 4) == c;
      if (!same) continue;
      bool ok;
      if (!verdict.TryGetValue(c, out ok)) {
        ok = false;
        foreach (var q in palette) if (SegmentDistance(c, q, q) <= tolerance) { ok = true; break; }
        verdict[c] = ok;
      }
      if (!ok) { filled++; int k; off.TryGetValue(c, out k); off[c] = k + 1; }
    }
  var sorted = new System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<int, int>>(off);
  sorted.Sort((l, r) => r.Value.CompareTo(l.Value));
  var top = new System.Collections.Generic.List<string>();
  for (int t = 0; t < sorted.Count && t < 8; t++) top.Add(string.Format("#{0:X6} x{1}", sorted[t].Key, sorted[t].Value));
  return new object[] { (double)filled / n, string.Join(", ", top) };
}

// Share of pixels that are not a palette colour or a blend of two, and the most common such colours.
public static object[] OffPalette(byte[] p, int[] palette, double tolerance) {
  int n = p.Length / 4;
  var verdict = new System.Collections.Generic.Dictionary<int, bool>();
  var off = new System.Collections.Generic.Dictionary<int, int>();
  int offCount = 0;
  for (int i = 0; i < n * 4; i += 4) {
    int c = Px(p, i);
    bool ok;
    if (!verdict.TryGetValue(c, out ok)) {
      ok = false;
      for (int a = 0; a < palette.Length && !ok; a++)
        for (int b = a; b < palette.Length && !ok; b++)
          ok = SegmentDistance(c, palette[a], palette[b]) <= tolerance;
      verdict[c] = ok;
    }
    if (!ok) { offCount++; int k; off.TryGetValue(c, out k); off[c] = k + 1; }
  }
  var top = new System.Collections.Generic.List<string>();
  var sorted = new System.Collections.Generic.List<System.Collections.Generic.KeyValuePair<int, int>>(off);
  sorted.Sort((x, y) => y.Value.CompareTo(x.Value));
  for (int t = 0; t < sorted.Count && t < 8; t++) top.Add(string.Format("#{0:X6} x{1}", sorted[t].Key, sorted[t].Value));
  return new object[] { (double)offCount / n, string.Join(", ", top) };
}

static object[] ModeOf(System.Collections.Generic.Dictionary<int, int> counts, int total) {
  int best = -1, bestCount = 0;
  foreach (var kv in counts) if (kv.Value > bestCount) { best = kv.Key; bestCount = kv.Value; }
  return new object[] { best, bestCount, total };
}

static double Distance(int a, int b) {
  double dr = (a >> 16 & 255) - (b >> 16 & 255), dg = (a >> 8 & 255) - (b >> 8 & 255), db = (a & 255) - (b & 255);
  return Math.Sqrt(dr * dr + dg * dg + db * db);
}

// The most common colour in the rectangle l,t to r,b of a BGRA image (right and bottom exclusive, clipped to the image),
// leaving out the rectangle il,it to ir,ib. Returns the colour as 0xRRGGBB (-1 when nothing is left), its count and the
// number of pixels counted.
public static object[] RingMode(byte[] p, int width, int height, int l, int t, int r, int b, int il, int it, int ir, int ib) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  var counts = new System.Collections.Generic.Dictionary<int, int>();
  int total = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      if (x >= il && x < ir && y >= it && y < ib) continue;
      int c = Px(p, (y * width + x) * 4);
      int k; counts.TryGetValue(c, out k); counts[c] = k + 1; total++;
    }
  return ModeOf(counts, total);
}

// The most common colour among the pixels of the rectangle l,t to r,b that differ from colour bg by more than tolerance
// (RGB distance) and are not the page colour page (within pageTolerance; page -1 means none). Returns the colour (-1 when
// none), its count and the number of pixels in the rectangle.
public static object[] ContrastMode(byte[] p, int width, int height, int l, int t, int r, int b, int bg, double tolerance, int page, double pageTolerance) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  var counts = new System.Collections.Generic.Dictionary<int, int>();
  int total = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      int c = Px(p, (y * width + x) * 4);
      total++;
      if (Distance(c, bg) <= tolerance) continue;
      if (page >= 0 && Distance(c, page) <= pageTolerance) continue;
      int k; counts.TryGetValue(c, out k); counts[c] = k + 1;
    }
  return ModeOf(counts, total);
}

// The most common colour inside the rectangle l,t to r,b that is not the page colour (within pageTolerance; page -1 means
// none): the colour the text sits on. When surround, the colour of the box's border, is itself the page colour, the page
// counts, since the text sits on the page. Returns the colour (-1 when none), its count and the number of pixels in the
// rectangle, page pixels included.
public static object[] BackgroundMode(byte[] p, int width, int height, int l, int t, int r, int b, int surround, int page, double pageTolerance) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  bool onPage = page >= 0 && surround >= 0 && Distance(surround, page) <= pageTolerance;
  var counts = new System.Collections.Generic.Dictionary<int, int>();
  int total = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      int c = Px(p, (y * width + x) * 4);
      total++;
      if (!onPage && page >= 0 && Distance(c, page) <= pageTolerance) continue;
      int k; counts.TryGetValue(c, out k); counts[c] = k + 1;
    }
  return ModeOf(counts, total);
}

// The bounding box of the pixels in the rectangle l,t to r,b that differ from colour bg by more than tolerance (RGB
// distance) and are not the page colour page (within pageTolerance; page -1 means none). Returns left, top, right and
// bottom (right and bottom exclusive), the number of such pixels and the number of page pixels in the rectangle. The count
// is 0 when there are none, and the box is then empty.
public static int[] InkBox(byte[] p, int width, int height, int l, int t, int r, int b, int bg, double tolerance, int page, double pageTolerance) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  int minX = int.MaxValue, minY = int.MaxValue, maxX = -1, maxY = -1, count = 0, pageCount = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      int c = Px(p, (y * width + x) * 4);
      if (page >= 0 && Distance(c, page) <= pageTolerance) { pageCount++; continue; }
      if (Distance(c, bg) <= tolerance) continue;
      count++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  if (count == 0) return new int[] { 0, 0, 0, 0, 0, pageCount };
  return new int[] { minX, minY, maxX + 1, maxY + 1, count, pageCount };
}
'@
}

$script:HighContrastKey = 'HKCU:\Control Panel\Accessibility\HighContrast'
$script:HighContrastValueNames = @('High Contrast Scheme', 'Previous High Contrast Scheme MUI Value')

function Get-FoundryHighContrast {
  <# Whether high contrast is on for the user. #>
  [FoundryContrast.Native]::IsHighContrast()
}

function Set-FoundryHighContrast {
  <# Turns high contrast on or off. With -On and -Scheme, Windows applies that scheme. Per-user, no admin. #>
  param([Parameter(Mandatory)][bool]$On, [string]$Scheme = '')
  [FoundryContrast.Native]::SetHighContrast($On, $(if ($On -and $Scheme) { $Scheme } else { $null }))
}

function Get-FoundryHighContrastRegistry {
  <# The per-user values Windows keeps for the high contrast scheme: the current scheme, and the previous scheme that
     Windows applies when high contrast turns on again. A value that is absent is $null. #>
  $item = Get-ItemProperty -Path $script:HighContrastKey -ErrorAction SilentlyContinue
  $values = [ordered]@{}
  foreach ($name in $script:HighContrastValueNames) {
    $values[$name] = if ($null -ne $item -and $null -ne $item.PSObject.Properties[$name]) { [string]$item.$name } else { $null }
  }
  $values
}

function Set-FoundryHighContrastRegistry {
  <# Writes the scheme values; a $null value removes it. Write them with high contrast off, or Windows can overwrite them
     while it turns off. #>
  param([Parameter(Mandatory)]$Values)
  if (-not (Test-Path -Path $script:HighContrastKey)) { New-Item -Path $script:HighContrastKey -Force | Out-Null }
  foreach ($name in $script:HighContrastValueNames) {
    if ($null -eq $Values[$name]) { Remove-ItemProperty -Path $script:HighContrastKey -Name $name -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $script:HighContrastKey -Name $name -Value $Values[$name] }
  }
}

function Get-FoundrySysColor {
  <# A system colour as 0xRRGGBB. GetSysColor returns 0x00BBGGRR. #>
  param([Parameter(Mandatory)][int]$Index)
  $bgr = [FoundryContrast.Native]::GetSysColor($Index)
  [int]((($bgr -band 0xFF) -shl 16) -bor ($bgr -band 0xFF00) -bor (($bgr -shr 16) -band 0xFF))
}

function Get-FoundryPalette {
  <# The system colours that high contrast schemes set (GetSysColor indexes: window, text, highlight, button, frame and
     link colours), as 0xRRGGBB values without duplicates. #>
  $indexes = 5, 8, 13, 14, 15, 18, 17, 26, 2, 9, 3, 19, 6, 10, 11, 16, 20, 21, 22, 4, 7, 1
  $set = [Collections.Generic.HashSet[int]]::new()
  foreach ($i in $indexes) { [void]$set.Add((Get-FoundrySysColor -Index $i)) }
  , ([int[]]@($set))
}

function Get-FoundrySchemeColors {
  <# Window and WindowText of a high contrast theme file (for example hcblack.theme), as 0xRRGGBB. The file lists them in
     its [Control Panel\Colors] section as "R G B" decimal values. #>
  param([Parameter(Mandatory)][string]$ThemeFile)
  $path = Join-Path $env:WINDIR "Resources\Ease of Access Themes\$ThemeFile"
  if (-not [IO.File]::Exists($path)) { throw "High contrast theme file not found: $path" }
  $found = @{}
  $inColors = $false
  foreach ($line in [IO.File]::ReadAllLines($path)) {
    if ($line -match '^\[') { $inColors = ($line -eq '[Control Panel\Colors]'); continue }
    if ($inColors -and $line -match '^(Window|WindowText)=(\d+) (\d+) (\d+)\s*$') {
      $found[$Matches[1]] = ([int]$Matches[2] -shl 16) -bor ([int]$Matches[3] -shl 8) -bor [int]$Matches[4]
    }
  }
  if (-not $found.ContainsKey('Window') -or -not $found.ContainsKey('WindowText')) { throw "No Window and WindowText colors in $path" }
  [pscustomobject]@{ Window = [int]$found['Window']; WindowText = [int]$found['WindowText'] }
}

function Set-FoundryHighContrastScheme {
  <# Turns high contrast on with a named Windows scheme and reports whether the scheme applied: the window and window text
     system colours must equal the Window and WindowText values in its theme file. When high contrast turns on, Windows
     applies the scheme the user has recorded (the current and the previous one). The first attempt records nothing, as on
     a new profile, so the scheme named in lpszDefaultScheme applies; the second records the name in both values. The
     values are written with high contrast off. Returns Applied, Method, Recorded and the colours seen and expected. #>
  param([Parameter(Mandatory)][string]$Scheme, [Parameter(Mandatory)][string]$ThemeFile)
  $want = Get-FoundrySchemeColors -ThemeFile $ThemeFile
  $attempts = @(
    @{ Method = 'clean'; Values = [ordered]@{ 'High Contrast Scheme' = ''; 'Previous High Contrast Scheme MUI Value' = '' } }
    @{ Method = 'named'; Values = [ordered]@{ 'High Contrast Scheme' = $Scheme; 'Previous High Contrast Scheme MUI Value' = $Scheme } }
  )
  $method = $null
  foreach ($attempt in $attempts) {
    Set-FoundryHighContrast -On $false
    Start-Sleep -Seconds 1
    Set-FoundryHighContrastRegistry -Values $attempt.Values
    Set-FoundryHighContrast -On $true -Scheme $Scheme
    Start-Sleep -Seconds 3
    if (-not (Get-FoundryHighContrast)) { throw "${Scheme}: high contrast did not turn on" }
    if ((Get-FoundrySysColor -Index 5) -eq $want.Window -and (Get-FoundrySysColor -Index 8) -eq $want.WindowText) { $method = $attempt.Method; break }
  }
  $gotWindow = Get-FoundrySysColor -Index 5     # COLOR_WINDOW
  $gotText = Get-FoundrySysColor -Index 8       # COLOR_WINDOWTEXT
  [pscustomobject]@{
    Scheme = $Scheme; ThemeFile = $ThemeFile; Applied = (($gotWindow -eq $want.Window) -and ($gotText -eq $want.WindowText))
    Method = $method; Recorded = Get-FoundryHighContrastRegistry
    Window = $gotWindow; WindowText = $gotText; ExpectedWindow = $want.Window; ExpectedWindowText = $want.WindowText
  }
}

function Restore-FoundryHighContrast {
  <# Puts back the high contrast setting and the scheme values that a drive found (Get-FoundryHighContrast and
     Get-FoundryHighContrastRegistry). The values are written first, with high contrast still in the state it is in. #>
  param([Parameter(Mandatory)][bool]$On, [Parameter(Mandatory)]$Registry)
  Set-FoundryHighContrastRegistry -Values $Registry
  if ((Get-FoundryHighContrast) -ne $On) { Set-FoundryHighContrast -On $On }
}

function Read-FoundryPixels {
  <# The pixels of a PNG as a packed BGRA byte array, four bytes a pixel, row by row. #>
  param([Parameter(Mandatory)][string]$Path)
  $bmp = [Drawing.Bitmap]::new($Path)
  try {
    $data = $bmp.LockBits([Drawing.Rectangle]::new(0, 0, $bmp.Width, $bmp.Height), [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
      $row = $bmp.Width * 4
      $bytes = [byte[]]::new($row * $bmp.Height)
      for ($y = 0; $y -lt $bmp.Height; $y++) { [Runtime.InteropServices.Marshal]::Copy([IntPtr]::Add($data.Scan0, $y * $data.Stride), $bytes, $y * $row, $row) }
      , $bytes
    } finally { $bmp.UnlockBits($data) }
  } finally { $bmp.Dispose() }
}

function Get-FoundryMedianLuminance {
  <# Median relative luminance (0 to 1) of a PNG. A window that follows a light theme is above 0.75, a dark one below 0.25. #>
  param([Parameter(Mandatory)][string]$Path)
  [FoundryContrast.Native]::MedianLuminance((Read-FoundryPixels -Path $Path))
}

function Test-FoundryPalette {
  <# Checks a PNG of the window against a palette of system colours (Get-FoundryPalette). OffPalette is the share of
     pixels that are neither a palette colour nor a blend of two; FilledOffPalette is the share of pixels in filled areas
     (a 3 x 3 block of one colour) whose colour is not itself a palette colour. Each has its most common colours. Width is
     the PNG's width in pixels. The tolerances are RGB distances. #>
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][int]$Width, [Parameter(Mandatory)][int[]]$Palette,
    [double]$OffTolerance = 24.0, [double]$FilledTolerance = 8.0)
  $pixels = Read-FoundryPixels -Path $Path
  $off = [FoundryContrast.Native]::OffPalette($pixels, $Palette, $OffTolerance)
  $filled = [FoundryContrast.Native]::FilledOffPalette($pixels, $Width, $Palette, $FilledTolerance)
  [pscustomobject]@{
    OffPalette = [math]::Round([double]$off[0], 5); TopOffPalette = [string]$off[1]
    FilledOffPalette = [math]::Round([double]$filled[0], 5); TopFilledOffPalette = [string]$filled[1]
  }
}

function Get-FoundryRelativeLuminance {
  <# WCAG relative luminance (0 to 1) of a 0xRRGGBB colour. #>
  param([Parameter(Mandatory)][int]$Colour)
  $lin = @(foreach ($shift in 16, 8, 0) {
      $c = (($Colour -shr $shift) -band 255) / 255.0
      if ($c -le 0.03928) { $c / 12.92 } else { [math]::Pow(($c + 0.055) / 1.055, 2.4) }
    })
  0.2126 * $lin[0] + 0.7152 * $lin[1] + 0.0722 * $lin[2]
}

function Get-FoundryContrastRatio {
  <# WCAG contrast ratio (1 to 21) between two 0xRRGGBB colours, to two decimals. #>
  param([Parameter(Mandatory)][int]$Foreground, [Parameter(Mandatory)][int]$Background)
  $a = Get-FoundryRelativeLuminance -Colour $Foreground
  $b = Get-FoundryRelativeLuminance -Colour $Background
  [math]::Round(([math]::Max($a, $b) + 0.05) / ([math]::Min($a, $b) + 0.05), 2)
}

function Get-FoundryTextBackground {
  <# For each text element box (Left, Top, Right, Bottom and Name, in the window image's pixels, as Get-FoundryTextElements
     gives them). Surround is the most common colour along the element's own border, the colour around its text at the
     edge of the box. PageColour (0xRRGGBB; -1, the default, when there is none) is the colour of the page: in high contrast,
     the window's system colour. Its pixels are neither ink nor text, so a page that shows between the lines of a box is not
     read as a glyph. Ink is the smallest box around the pixels in the element's box that differ from Surround by more than
     InkTolerance and are not the page colour: the text, and any box behind it, with the empty space and the page left out.
     Background is the most common colour inside Ink, the colour the text sits on, with BackgroundShare, its share of the
     pixels in Ink; page pixels do not vote unless Surround is the page colour itself. Text is the most common colour inside
     Ink that differs from Background by more than TextTolerance (RGB distance) and is not the page colour, with TextPixels,
     how many pixels have it. Ratio is the WCAG contrast ratio of Text on Background. Outside is the most common colour of a
     ring Margin pixels around Ink, with RingShare its share in that colour. Left to Bottom are Ink's bounds; Page is the page
     colour and PageInBox the number of page pixels in the element's box. Source is copied from the element when it has one.
     Report only: nothing here decides pass or fail. Width and Height are the PNG's size in pixels. Known limits: when glyphs
     cover half of Ink or more, Background reads as the text colour; when an element's border is split between two colours,
     Surround and Ink can be wrong; text in the page colour cannot be told from the page. #>
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][int]$Width, [Parameter(Mandatory)][int]$Height,
    [Parameter(Mandatory)][AllowEmptyCollection()]$Texts, [int]$Margin = 4, [double]$InkTolerance = 24.0, [double]$TextTolerance = 24.0,
    [int]$PageColour = -1, [double]$PageTolerance = 24.0)
  $pixels = Read-FoundryPixels -Path $Path
  $page = [int]$PageColour
  $pageText = if ($page -ge 0) { '#{0:X6}' -f $page } else { $null }
  foreach ($t in $Texts) {
    $source = if ($t.PSObject.Properties['Source']) { $t.Source } else { $null }
    $borderMode = [FoundryContrast.Native]::RingMode($pixels, $Width, $Height, $t.Left, $t.Top, $t.Right, $t.Bottom, $t.Left + 1, $t.Top + 1, $t.Right - 1, $t.Bottom - 1)
    $surround = [int]$borderMode[0]
    $ink = [FoundryContrast.Native]::InkBox($pixels, $Width, $Height, $t.Left, $t.Top, $t.Right, $t.Bottom, $surround, $InkTolerance, $page, $PageTolerance)
    $pageInBox = [int]$ink[5]
    if ($ink[4] -eq 0) {
      [pscustomobject]@{
        Name = $t.Name; Source = $source; Surround = if ($surround -ge 0) { '#{0:X6}' -f $surround } else { $null }
        Page = $pageText; PageInBox = $pageInBox
        Left = $t.Left; Top = $t.Top; Right = $t.Right; Bottom = $t.Bottom
        Background = $null; BackgroundShare = $null; Text = $null; TextPixels = 0; Ratio = $null; Outside = $null; RingShare = $null
      }
      continue
    }
    $l = $ink[0]; $top = $ink[1]; $r = $ink[2]; $b = $ink[3]
    $inside = [FoundryContrast.Native]::BackgroundMode($pixels, $Width, $Height, $l, $top, $r, $b, $surround, $page, $PageTolerance)
    $background = [int]$inside[0]
    $backgroundShare = if ($inside[2] -gt 0) { [math]::Round([double]$inside[1] / [double]$inside[2], 2) } else { $null }
    $text = [FoundryContrast.Native]::ContrastMode($pixels, $Width, $Height, $l, $top, $r, $b, $background, $TextTolerance, $page, $PageTolerance)
    $textColour = [int]$text[0]
    $outside = [FoundryContrast.Native]::RingMode($pixels, $Width, $Height, $l - $Margin, $top - $Margin, $r + $Margin, $b + $Margin, $l, $top, $r, $b)
    $outsideColour = [int]$outside[0]
    $outsideShare = if ($outside[2] -gt 0) { [math]::Round([double]$outside[1] / [double]$outside[2], 2) } else { $null }
    [pscustomobject]@{
      Name = $t.Name; Source = $source
      Surround = if ($surround -ge 0) { '#{0:X6}' -f $surround } else { $null }
      Page = $pageText; PageInBox = $pageInBox
      Left = $l; Top = $top; Right = $r; Bottom = $b
      Background = if ($background -ge 0) { '#{0:X6}' -f $background } else { $null }
      BackgroundShare = $backgroundShare
      Text = if ($textColour -ge 0) { '#{0:X6}' -f $textColour } else { $null }
      TextPixels = [int]$text[1]
      Ratio = if ($textColour -ge 0 -and $background -ge 0) { Get-FoundryContrastRatio -Foreground $textColour -Background $background } else { $null }
      Outside = if ($outsideColour -ge 0) { '#{0:X6}' -f $outsideColour } else { $null }
      RingShare = $outsideShare
    }
  }
}

function Test-FoundryTextBackgroundSelfTest {
  <# A self-test of Get-FoundryTextBackground on a synthetic PNG written to Path (its folder must exist). The image is 200 x 100:
     a black page with a gray box (10..109 x 10..59) and three element boxes, each with two white 40 x 1 strokes. 'on box' is
     30..89 x 30..39, on the box (strokes at rows 33 and 37). 'on window' is 30..89 x 80..89, on the page (strokes at rows 83 and
     87). 'box and page' is 30..89 x 40..61: rows 40 to 59 are on the box and rows 60 and 61 are page below it (strokes at rows
     43 and 47). Black is given as the page colour. Expected: gray #808080 behind white text at 3.95:1 on the box, black behind
     white at 21:1 on the window, and gray behind white at 3.95:1 in the third element, with 80 text pixels in each. The page
     pixels in the three element boxes are 0, 520 and 120. Without the page colour the third element reads black text at 5.32:1,
     the page taken for text; the page check is what guards that. Returns Problems (empty when the helper gives the expected
     values) and Rows (what it gave). #>
  param([Parameter(Mandatory)][string]$Path)
  Add-Type -AssemblyName System.Drawing
  $bmp = [Drawing.Bitmap]::new(200, 100, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [Drawing.Graphics]::FromImage($bmp)
  try {
    $g.Clear([Drawing.Color]::Black)
    $gray = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(128, 128, 128))
    $white = [Drawing.SolidBrush]::new([Drawing.Color]::White)
    $g.FillRectangle($gray, 10, 10, 100, 50)
    foreach ($y in 33, 37, 43, 47, 83, 87) { $g.FillRectangle($white, 40, $y, 40, 1) }
    $bmp.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
  } finally { $g.Dispose(); $bmp.Dispose() }
  $rows = @(Get-FoundryTextBackground -Path $Path -Width 200 -Height 100 -PageColour 0x000000 -Texts @(
      [pscustomobject]@{ Name = 'on box'; Left = 30; Top = 30; Right = 90; Bottom = 40 }
      [pscustomobject]@{ Name = 'on window'; Left = 30; Top = 80; Right = 90; Bottom = 90 }
      [pscustomobject]@{ Name = 'box and page'; Left = 30; Top = 40; Right = 90; Bottom = 62 }
    ))
  $expect = @(
    @{ Surround = '#808080'; Background = '#808080'; Text = '#FFFFFF'; Ratio = 3.95; TextPixels = 80; PageInBox = 0 }
    @{ Surround = '#000000'; Background = '#000000'; Text = '#FFFFFF'; Ratio = 21; TextPixels = 80; PageInBox = 520 }
    @{ Surround = '#808080'; Background = '#808080'; Text = '#FFFFFF'; Ratio = 3.95; TextPixels = 80; PageInBox = 120 }
  )
  $problems = [Collections.Generic.List[string]]::new()
  if ($rows.Count -ne $expect.Count) { $problems.Add("expected $($expect.Count) rows, got $($rows.Count)") }
  for ($i = 0; $i -lt [math]::Min($rows.Count, $expect.Count); $i++) {
    foreach ($key in 'Surround', 'Background', 'Text', 'Ratio', 'TextPixels', 'PageInBox') {
      if ($rows[$i].$key -ne $expect[$i][$key]) { $problems.Add("'$($rows[$i].Name)': $key is $($rows[$i].$key), expected $($expect[$i][$key])") }
    }
  }
  [pscustomobject]@{ Problems = @($problems); Rows = $rows }
}

Export-ModuleMember -Function Get-FoundryHighContrast, Set-FoundryHighContrast, Get-FoundryHighContrastRegistry,
  Set-FoundryHighContrastRegistry, Get-FoundrySysColor, Get-FoundryPalette, Get-FoundrySchemeColors,
  Set-FoundryHighContrastScheme, Restore-FoundryHighContrast, Read-FoundryPixels, Get-FoundryMedianLuminance, Test-FoundryPalette,
  Get-FoundryTextBackground, Get-FoundryContrastRatio, Test-FoundryTextBackgroundSelfTest
