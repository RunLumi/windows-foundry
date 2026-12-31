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
// (RGB distance). Returns the colour (-1 when none), its count and the number of pixels in the rectangle.
public static object[] ContrastMode(byte[] p, int width, int height, int l, int t, int r, int b, int bg, double tolerance) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  var counts = new System.Collections.Generic.Dictionary<int, int>();
  int total = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      int c = Px(p, (y * width + x) * 4);
      total++;
      if (Distance(c, bg) <= tolerance) continue;
      int k; counts.TryGetValue(c, out k); counts[c] = k + 1;
    }
  return ModeOf(counts, total);
}

// The bounding box of the pixels in the rectangle l,t to r,b that differ from colour bg by more than tolerance (RGB
// distance). Returns left, top, right and bottom (right and bottom exclusive) and the number of such pixels; the count is 0
// when there are none, and the box is then empty.
public static int[] InkBox(byte[] p, int width, int height, int l, int t, int r, int b, int bg, double tolerance) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  int minX = int.MaxValue, minY = int.MaxValue, maxX = -1, maxY = -1, count = 0;
  for (int y = t; y < b; y++)
    for (int x = l; x < r; x++) {
      if (Distance(Px(p, (y * width + x) * 4), bg) <= tolerance) continue;
      count++;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
  if (count == 0) return new int[] { 0, 0, 0, 0, 0 };
  return new int[] { minX, minY, maxX + 1, maxY + 1, count };
}

// Regions: the colours, other than bg, that make up a page area inside the rectangle l,t to r,b. A colour is one when solid
// blobs (4-connected runs of one colour that fill at least nine tenths of their bounding box) of at least minBlob pixels cover
// half of its pixels, or when one or two blobs of at least minBlob pixels do. A page gap, a box or an irregular page area is
// that. Large text is many glyph blobs, so it is not a region. Returns
// {colour, pixels in large blobs, pixels of the colour} for each region, largest first (an empty array when there is none).
public static int[] LargeBlobs(byte[] p, int width, int height, int l, int t, int r, int b, int bg, int minBlob) {
  l = Math.Max(0, l); t = Math.Max(0, t); r = Math.Min(width, r); b = Math.Min(height, b);
  int w = r - l, h = b - t;
  if (w <= 0 || h <= 0) return new int[0];
  var colour = new int[w * h];
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++) colour[y * w + x] = Px(p, ((t + y) * width + (l + x)) * 4);
  var seen = new bool[w * h];
  var stack = new int[w * h];
  var total = new System.Collections.Generic.Dictionary<int, int>();
  var large = new System.Collections.Generic.Dictionary<int, int>();
  var solid = new System.Collections.Generic.Dictionary<int, int>();
  var count = new System.Collections.Generic.Dictionary<int, int>();
  for (int start = 0; start < w * h; start++) {
    if (seen[start]) continue;
    int c = colour[start];
    int sp = 0, size = 0, minX = w, maxX = -1, minY = h, maxY = -1;
    stack[sp++] = start; seen[start] = true;
    while (sp > 0) {
      int q = stack[--sp]; size++;
      int qx = q % w, qy = q / w, n;
      if (qx < minX) minX = qx;
      if (qx > maxX) maxX = qx;
      if (qy < minY) minY = qy;
      if (qy > maxY) maxY = qy;
      if (qx > 0 && !seen[n = q - 1] && colour[n] == c) { seen[n] = true; stack[sp++] = n; }
      if (qx < w - 1 && !seen[n = q + 1] && colour[n] == c) { seen[n] = true; stack[sp++] = n; }
      if (qy > 0 && !seen[n = q - w] && colour[n] == c) { seen[n] = true; stack[sp++] = n; }
      if (qy < h - 1 && !seen[n = q + w] && colour[n] == c) { seen[n] = true; stack[sp++] = n; }
    }
    int k;
    total.TryGetValue(c, out k); total[c] = k + size;
    if (size < minBlob) continue;
    large.TryGetValue(c, out k); large[c] = k + size;
    count.TryGetValue(c, out k); count[c] = k + 1;
    int box = (maxX - minX + 1) * (maxY - minY + 1);
    if (size * 10 >= box * 9) { solid.TryGetValue(c, out k); solid[c] = k + size; }
  }
  var found = new System.Collections.Generic.List<int[]>();
  foreach (var kv in total) {
    if (kv.Key == bg) continue;
    int lg, sol, n;
    large.TryGetValue(kv.Key, out lg); solid.TryGetValue(kv.Key, out sol); count.TryGetValue(kv.Key, out n);
    bool page = (sol > 0 && sol * 2 >= kv.Value) || (n >= 1 && n <= 2 && lg * 2 >= kv.Value);
    if (page) found.Add(new int[] { kv.Key, lg, kv.Value });
  }
  found.Sort((u, v) => v[1].CompareTo(u[1]));
  var flat = new int[found.Count * 3];
  for (int i = 0; i < found.Count; i++) { flat[i * 3] = found[i][0]; flat[i * 3 + 1] = found[i][1]; flat[i * 3 + 2] = found[i][2]; }
  return flat;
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
     edge of the box. Ink is the smallest box around the pixels in the element's box that differ from Surround by more than
     InkTolerance: the text, and any box or page area behind it that differs from Surround, with the empty space left out.
     Background is the most common colour inside Ink, the colour the text sits on, with BackgroundShare, its share of Ink.
     Region is a colour, other than Background, that makes up a page area inside the element: solid blobs (4-connected runs of
     one colour that fill at least nine tenths of their bounding box) of at least 2% of Ink's pixels and at least 100 cover half
     its pixels, or one or two blobs of that size do. A page gap, a box or an irregular page area is that. Large text is many
     glyph blobs, so it is measured; a text of one or two large glyphs can read as a region.
     RegionPixels counts them. When there is a region, the element is not measured: Text and Ratio are null, because the
     helper cannot tell its text from the region. Otherwise Text is the most common colour inside Ink that differs from
     Background by more than TextTolerance (RGB distance), with TextPixels, how many pixels have it, and Ratio is the WCAG
     contrast ratio of Text on Background. Outside is the most common colour of a ring Margin pixels around Ink, with
     RingShare its share in that colour. Left to Bottom are Ink's bounds. Source is copied from the element when it has one.
     Report only: nothing here decides pass or fail. Width and Height are the PNG's size in pixels. Known limits: when glyphs
     cover half of Ink or more, Background reads as the text colour; when an element's border is split between two colours,
     Surround and Ink can be wrong; a page area split into three or more pieces that are not solid, and a page gap split into
     small pieces, are not detected. #>
  param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][int]$Width, [Parameter(Mandatory)][int]$Height,
    [Parameter(Mandatory)][AllowEmptyCollection()]$Texts, [int]$Margin = 4, [double]$InkTolerance = 24.0, [double]$TextTolerance = 24.0)
  $pixels = Read-FoundryPixels -Path $Path
  foreach ($t in $Texts) {
    $source = if ($t.PSObject.Properties['Source']) { $t.Source } else { $null }
    $borderMode = [FoundryContrast.Native]::RingMode($pixels, $Width, $Height, $t.Left, $t.Top, $t.Right, $t.Bottom, $t.Left + 1, $t.Top + 1, $t.Right - 1, $t.Bottom - 1)
    $surround = [int]$borderMode[0]
    $ink = [FoundryContrast.Native]::InkBox($pixels, $Width, $Height, $t.Left, $t.Top, $t.Right, $t.Bottom, $surround, $InkTolerance)
    if ($ink[4] -eq 0) {
      [pscustomobject]@{
        Name = $t.Name; Source = $source; Surround = if ($surround -ge 0) { '#{0:X6}' -f $surround } else { $null }
        Left = $t.Left; Top = $t.Top; Right = $t.Right; Bottom = $t.Bottom
        Background = $null; BackgroundShare = $null; Region = $null; RegionPixels = 0
        Text = $null; TextPixels = 0; Ratio = $null; Outside = $null; RingShare = $null
      }
      continue
    }
    $l = $ink[0]; $top = $ink[1]; $r = $ink[2]; $b = $ink[3]
    $inside = [FoundryContrast.Native]::RingMode($pixels, $Width, $Height, $l, $top, $r, $b, 0, 0, 0, 0)
    $background = [int]$inside[0]
    $backgroundShare = if ($inside[2] -gt 0) { [math]::Round([double]$inside[1] / [double]$inside[2], 2) } else { $null }
    $minBlob = [math]::Max(100, [int][math]::Floor(0.02 * ($r - $l) * ($b - $top)))
    $blobs = @([FoundryContrast.Native]::LargeBlobs($pixels, $Width, $Height, $l, $top, $r, $b, $background, $minBlob))
    $region = $null; $regionPixels = 0
    if ($blobs.Count -ge 3) { $region = '#{0:X6}' -f [int]$blobs[0]; $regionPixels = [int]$blobs[1] }
    $textColour = -1; $textPixels = 0
    if (-not $region) {
      $text = [FoundryContrast.Native]::ContrastMode($pixels, $Width, $Height, $l, $top, $r, $b, $background, $TextTolerance)
      $textColour = [int]$text[0]; $textPixels = [int]$text[1]
    }
    $outside = [FoundryContrast.Native]::RingMode($pixels, $Width, $Height, $l - $Margin, $top - $Margin, $r + $Margin, $b + $Margin, $l, $top, $r, $b)
    $outsideColour = [int]$outside[0]
    $outsideShare = if ($outside[2] -gt 0) { [math]::Round([double]$outside[1] / [double]$outside[2], 2) } else { $null }
    [pscustomobject]@{
      Name = $t.Name; Source = $source
      Surround = if ($surround -ge 0) { '#{0:X6}' -f $surround } else { $null }
      Left = $l; Top = $top; Right = $r; Bottom = $b
      Background = if ($background -ge 0) { '#{0:X6}' -f $background } else { $null }
      BackgroundShare = $backgroundShare
      Region = $region; RegionPixels = $regionPixels
      Text = if ($textColour -ge 0) { '#{0:X6}' -f $textColour } else { $null }
      TextPixels = $textPixels
      Ratio = if ($textColour -ge 0 -and $background -ge 0) { Get-FoundryContrastRatio -Foreground $textColour -Background $background } else { $null }
      Outside = if ($outsideColour -ge 0) { '#{0:X6}' -f $outsideColour } else { $null }
      RingShare = $outsideShare
    }
  }
}

function Test-FoundryTextBackgroundSelfTest {
  <# A self-test of Get-FoundryTextBackground on a synthetic PNG written to Path (its folder must exist). The image is 200 x 100:
     a black page with a gray box (10..109 x 10..59) and three element boxes, each with two white 40 x 1 strokes, a title and a comb. 'on box' is
     30..89 x 30..39, on the box (strokes at rows 33 and 37). 'on window' is 30..89 x 80..89, on the page (strokes at rows 83 and
     87). 'box and page' is 30..89 x 40..61: rows 40 to 59 are on the box and rows 60 and 61 are black page below it (strokes at
     rows 43 and 47). Expected: gray #808080 behind white text at 3.95:1 on the box, with 80 text pixels; black behind white at
     21:1 on the window, with 80 text pixels; and gray behind a black region, #000000 with 120 pixels, which is not measured (no
     Text and no Ratio): the page area between the text and the box is not text. 'title' is 115..194 x 66..95: three white rings
     (5 px strokes, 21 px across), glyph-like blobs larger than the 100 px floor that are not solid, so they are not a region:
     white on black at 21:1, with its text measured. 'comb page' is 12..103 x 12..27: a black comb in the gray box (a 2-row bar
     with eight 2 px teeth), one blob of 248 px that fills 41% of its box: a page area, so a region, though not solid. Returns
     Problems (empty when the helper gives the expected values) and Rows
     (what it gave). #>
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
    # 'title': three white rings, glyph-like blobs larger than the 100 px floor and not solid (a glyph has holes).
    $ring = [Drawing.Pen]::new([Drawing.Color]::White, 5)
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::None
    foreach ($x in 120, 146, 172) { $g.DrawEllipse($ring, $x, 70, 16, 16) }
    # 'comb page': a black comb inside the gray box, one blob of 248 px that fills 41% of its box: a page area, not solid.
    $black = [Drawing.SolidBrush]::new([Drawing.Color]::Black)
    $g.FillRectangle($black, 15, 15, 76, 2)
    foreach ($x in 15, 25, 35, 45, 55, 65, 75, 85) { $g.FillRectangle($black, $x, 17, 2, 6) }
    $bmp.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
  } finally { $g.Dispose(); $bmp.Dispose() }
  $rows = @(Get-FoundryTextBackground -Path $Path -Width 200 -Height 100 -Texts @(
      [pscustomobject]@{ Name = 'on box'; Left = 30; Top = 30; Right = 90; Bottom = 40 }
      [pscustomobject]@{ Name = 'on window'; Left = 30; Top = 80; Right = 90; Bottom = 90 }
      [pscustomobject]@{ Name = 'box and page'; Left = 30; Top = 40; Right = 90; Bottom = 62 }
      [pscustomobject]@{ Name = 'title'; Left = 115; Top = 66; Right = 195; Bottom = 96 }
      [pscustomobject]@{ Name = 'comb page'; Left = 12; Top = 12; Right = 104; Bottom = 28 }
    ))
  $expect = @(
    @{ Surround = '#808080'; Background = '#808080'; Region = $null; RegionPixels = 0; Text = '#FFFFFF'; Ratio = 3.95; TextPixels = 80 }
    @{ Surround = '#000000'; Background = '#000000'; Region = $null; RegionPixels = 0; Text = '#FFFFFF'; Ratio = 21; TextPixels = 80 }
    @{ Surround = '#808080'; Background = '#808080'; Region = '#000000'; RegionPixels = 120; Text = $null; Ratio = $null; TextPixels = 0 }
    @{ Surround = '#000000'; Background = '#000000'; Region = $null; RegionPixels = 0; Text = '#FFFFFF'; Ratio = 21; TextPixels = 732 }
    @{ Surround = '#808080'; Background = '#808080'; Region = '#000000'; RegionPixels = 248; Text = $null; Ratio = $null; TextPixels = 0 }
  )
  $problems = [Collections.Generic.List[string]]::new()
  if ($rows.Count -ne $expect.Count) { $problems.Add("expected $($expect.Count) rows, got $($rows.Count)") }
  for ($i = 0; $i -lt [math]::Min($rows.Count, $expect.Count); $i++) {
    foreach ($key in 'Surround', 'Background', 'Region', 'RegionPixels', 'Text', 'Ratio', 'TextPixels') {
      if ($rows[$i].$key -ne $expect[$i][$key]) { $problems.Add("'$($rows[$i].Name)': $key is $($rows[$i].$key), expected $($expect[$i][$key])") }
    }
  }
  [pscustomobject]@{ Problems = @($problems); Rows = $rows }
}

Export-ModuleMember -Function Get-FoundryHighContrast, Set-FoundryHighContrast, Get-FoundryHighContrastRegistry,
  Set-FoundryHighContrastRegistry, Get-FoundrySysColor, Get-FoundryPalette, Get-FoundrySchemeColors,
  Set-FoundryHighContrastScheme, Restore-FoundryHighContrast, Read-FoundryPixels, Get-FoundryMedianLuminance, Test-FoundryPalette,
  Get-FoundryTextBackground, Get-FoundryContrastRatio, Test-FoundryTextBackgroundSelfTest
