# Shared UI Automation helpers for driving Windows Foundry apps from PowerShell.
# Replaces the ById/Set-Val/Get-Val/Invoke-Button helpers each drive script used to copy.
# Import with: Import-Module (Join-Path $repo 'tools/uitest/FoundryUi.psm1') -Force
Set-StrictMode -Version Latest
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing

$script:U = [Windows.Automation.AutomationElement]
$script:Scope = [Windows.Automation.TreeScope]

Add-Type -Namespace FoundryUi -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
[DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
[DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr hWnd, int attribute, out RECT value, int size);
public struct RECT { public int Left, Top, Right, Bottom; }
'@
# Per-monitor DPI awareness so window rectangles are in physical pixels.
[void][FoundryUi.Native]::SetProcessDpiAwarenessContext([IntPtr]::new(-4))

function Start-FoundryApp {
  <# Starts an app and waits for its top-level UI Automation window. Returns @{ Process; Window; StartupMs }.
     With -AppUserModelId (<PackageFamilyName>!App of an installed MSIX package) the app is activated through the shell,
     so it runs with its package identity, and its process is the one whose executable path is -Exe.
     With -Credential the app runs as that local user (Start-Process -Credential). The app inherits the caller's
     environment, so put the user's TEMP, LOCALAPPDATA and similar values in -Environment, and make -WorkingDirectory a
     folder that user can read.
     With -AppUserModelId and -Activate, the scriptblock performs the activation instead of the default shell call (for
     example, in another user's logon session, see FoundryAccount.psm1); the process and window are still found here. #>
  param([Parameter(Mandatory)][string]$Exe, [string[]]$Arguments = @(), [hashtable]$Environment = @{}, [int]$TimeoutSeconds = 30, [string]$AppUserModelId = '',
    [pscredential]$Credential, [string]$WorkingDirectory = '', [scriptblock]$Activate = $null)
  if (-not (Test-Path $Exe)) { throw "App executable not found: $Exe" }
  $saved = @{}
  foreach ($k in $Environment.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $Environment[$k]) }
  try {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    if ($AppUserModelId) {
      if ($Arguments.Count) { throw 'Arguments cannot be passed with -AppUserModelId.' }
      if ($Credential) { throw '-Credential cannot be combined with -AppUserModelId.' }
      $name = [IO.Path]::GetFileNameWithoutExtension($Exe)
      $before = @(Get-Process -Name $name -ErrorAction SilentlyContinue | ForEach-Object Id)
      if ($Activate) { & $Activate } else { Start-Process "shell:AppsFolder\$AppUserModelId" }
      $process = $null
      while (-not $process -and $clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        Start-Sleep -Milliseconds 100
        $process = Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object { $_.Id -notin $before -and $_.Path -eq $Exe } | Select-Object -First 1
      }
      if (-not $process) { throw "No process for $AppUserModelId within $TimeoutSeconds s: $Exe" }
    } else {
      $start = @{ FilePath = $Exe; PassThru = $true }
      if ($Arguments.Count) { $start.ArgumentList = $Arguments }
      if ($WorkingDirectory) { $start.WorkingDirectory = $WorkingDirectory }
      if ($Credential) { $start.Credential = $Credential }
      $process = Start-Process @start
    }
  } finally {
    foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  }
  $condition = [Windows.Automation.PropertyCondition]::new($script:U::ProcessIdProperty, $process.Id)
  $window = $null
  while (-not $window -and $clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
    if ($process.HasExited) { throw "App exited during startup with code $($process.ExitCode): $Exe" }
    Start-Sleep -Milliseconds 100
    $window = $script:U::RootElement.FindFirst($script:Scope::Children, $condition)
  }
  if (-not $window) { Stop-Process -Id $process.Id -ErrorAction SilentlyContinue; throw "No window within $TimeoutSeconds s: $Exe" }
  [pscustomobject]@{ Process = $process; Window = $window; StartupMs = [int]$clock.Elapsed.TotalMilliseconds }
}

function Maximize-FoundryWindow {
  <# Maximizes the app's window. GitHub's runner opens a new window 754 px wide, where the command bar moves Move, Undo
     batches and the CSV commands into its overflow menu; a maximized window shows every command. #>
  param([Parameter(Mandatory)]$App)
  $App.Window.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([Windows.Automation.WindowVisualState]::Maximized)
  Start-Sleep -Milliseconds 500
}

function Stop-FoundryApp {
  param([Parameter(Mandatory)]$App)
  if (-not $App.Process.HasExited) { Stop-Process -Id $App.Process.Id -ErrorAction SilentlyContinue; $App.Process.WaitForExit(5000) | Out-Null }
}

function Close-FoundryApp {
  <# Closes the window as a user does (CloseMainWindow), so shutdown work runs and is observed. Throws if it stays open. #>
  param([Parameter(Mandatory)]$App, [int]$TimeoutMs = 15000)
  [void]$App.Process.CloseMainWindow()
  if (-not $App.Process.WaitForExit($TimeoutMs)) { Stop-Process -Id $App.Process.Id -Force; throw "The app did not close within $TimeoutMs ms" }
  Start-Sleep -Milliseconds 200
}

function Wait-FoundryEnabled {
  <# Waits until the element with the AutomationId is enabled, for example a command that a batch disables while it runs. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id, [int]$TimeoutMs = 60000)
  $e = Find-FoundryElement $App $Id
  $clock = [Diagnostics.Stopwatch]::StartNew()
  while (-not $e.Current.IsEnabled) {
    if ($clock.ElapsedMilliseconds -gt $TimeoutMs) { throw "$Id stayed disabled for $TimeoutMs ms" }
    Start-Sleep -Milliseconds 50
  }
}

function Find-FoundryElement {
  <# Waits for a descendant by AutomationId (default) or Name. Throws with the id when it never appears. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id, [switch]$ByName, [int]$TimeoutMs = 10000)
  $property = if ($ByName) { $script:U::NameProperty } else { $script:U::AutomationIdProperty }
  $condition = [Windows.Automation.PropertyCondition]::new($property, $Id)
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $e = $App.Window.FindFirst($script:Scope::Descendants, $condition)
    if ($e) { return $e }
    Start-Sleep -Milliseconds 100
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  throw "Element not found: $Id"
}

function Set-FoundryValue {
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id, [Parameter(Mandatory)][AllowEmptyString()][string]$Value)
  (Find-FoundryElement $App $Id).GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue($Value)
}

function Get-FoundryValue {
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id)
  $e = Find-FoundryElement $App $Id
  $pattern = $null
  if ($e.TryGetCurrentPattern([Windows.Automation.ValuePattern]::Pattern, [ref]$pattern)) { return $pattern.Current.Value }
  $e.Current.Name
}

function Invoke-FoundryButton {
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id)
  (Find-FoundryElement $App $Id).GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
}

function Wait-FoundryText {
  <# Waits until an element's value or name matches a regex (or stops matching, with -Not). Returns the final text. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Id, [Parameter(Mandatory)][string]$Pattern, [switch]$Not, [int]$TimeoutMs = 30000)
  $clock = [Diagnostics.Stopwatch]::StartNew()
  do {
    $text = Get-FoundryValue $App $Id
    if (($text -match $Pattern) -ne [bool]$Not) { return $text }
    Start-Sleep -Milliseconds 50
  } while ($clock.ElapsedMilliseconds -lt $TimeoutMs)
  throw "Timed out waiting for $Id to $(if ($Not) { 'stop matching' } else { 'match' }) '$Pattern'; last text: $text"
}

function Get-FoundryAccessibilityIssues {
  <# Lists interactive controls a screen reader cannot name, and controls with no AutomationId to drive. #>
  param([Parameter(Mandatory)]$App)
  $interactive = 'Button|Edit|CheckBox|RadioButton|ComboBox|ListItem|MenuItem|Hyperlink|Slider|TabItem|ToggleButton'
  $all = $App.Window.FindAll($script:Scope::Descendants, [Windows.Automation.Condition]::TrueCondition)
  foreach ($e in $all) {
    $c = $e.Current
    if (-not $c.ControlType) { continue }   # Some WinUI parts report no control type; strict mode would throw.
    $type = $c.ControlType.ProgrammaticName -replace '^ControlType\.', ''
    if ($type -notmatch "^($interactive)$" -or $c.IsOffscreen) { continue }
    if (-not $c.Name.Trim()) { [pscustomobject]@{ Issue = 'NoAccessibleName'; Type = $type; AutomationId = $c.AutomationId } }
  }
}

function Save-FoundryWindowImage {
  <# Captures the app window as PNG. Uses PrintWindow with full content so covering windows are not included. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Path)
  $hwnd = [IntPtr]$App.Window.Current.NativeWindowHandle
  [void][FoundryUi.Native]::SetForegroundWindow($hwnd)
  Start-Sleep -Milliseconds 400
  $r = [FoundryUi.Native+RECT]::new()
  if (-not [FoundryUi.Native]::GetWindowRect($hwnd, [ref]$r)) { throw 'GetWindowRect failed' }
  $w = $r.Right - $r.Left; $h = $r.Bottom - $r.Top
  if ($w -le 0 -or $h -le 0) { throw "Window has no size: ${w}x$h" }
  # GetWindowRect includes the invisible resize border; DWM's extended frame bounds are the visible window.
  $v = [FoundryUi.Native+RECT]::new()
  if ([FoundryUi.Native]::DwmGetWindowAttribute($hwnd, 9, [ref]$v, 16) -ne 0) { $v = $r }
  $crop = [Drawing.Rectangle]::new($v.Left - $r.Left, $v.Top - $r.Top, $v.Right - $v.Left, $v.Bottom - $v.Top)
  $full = [Drawing.Bitmap]::new($w, $h)
  $g = [Drawing.Graphics]::FromImage($full)
  try {
    $hdc = $g.GetHdc()
    $ok = [FoundryUi.Native]::PrintWindow($hwnd, $hdc, 2)
    $g.ReleaseHdc($hdc)
    if (-not $ok) { $g.CopyFromScreen($r.Left, $r.Top, 0, 0, $full.Size) }
    $bitmap = $full.Clone($crop, $full.PixelFormat)
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    $bitmap.Save($Path, [Drawing.Imaging.ImageFormat]::Png)
    $w = $crop.Width; $h = $crop.Height
    $bitmap.Dispose()
  } finally { $g.Dispose(); $full.Dispose() }
  [pscustomobject]@{ Path = $Path; Width = $w; Height = $h; Dpi = [FoundryUi.Native]::GetDpiForWindow($hwnd) }
}

function Set-FoundryAppTheme {
  <# Sets the per-user app theme that WinUI apps follow. Returns the previous value so callers can restore it. #>
  param([Parameter(Mandatory)][ValidateSet('Light', 'Dark')][string]$Theme)
  $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
  if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
  $previous = (Get-ItemProperty -Path $key -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme
  Set-ItemProperty -Path $key -Name AppsUseLightTheme -Value ([int]($Theme -eq 'Light')) -Type DWord
  $previous
}

function Restore-FoundryAppTheme {
  param($Previous)
  $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
  if ($null -eq $Previous) { Remove-ItemProperty -Path $key -Name AppsUseLightTheme -ErrorAction SilentlyContinue }
  else { Set-ItemProperty -Path $key -Name AppsUseLightTheme -Value $Previous -Type DWord }
}

function Get-FoundryElementBox {
  <# An element's bounding rectangle in physical pixels: Left, Top, Right, Bottom, and Empty when it has no bounds. #>
  param([Parameter(Mandatory)]$Element)
  $r = $Element.Current.BoundingRectangle
  [pscustomobject]@{ Left = $r.Left; Top = $r.Top; Right = $r.Right; Bottom = $r.Bottom; Empty = $r.IsEmpty }
}

function Get-FoundryWindowFrame {
  <# The visible window in physical pixels: its DWM extended frame, which leaves out the invisible resize border that
     GetWindowRect includes. Same rectangle as Get-FoundryElementBox, so both work with Test-FoundryBoxInside. #>
  param([Parameter(Mandatory)]$App)
  $hwnd = [IntPtr]$App.Window.Current.NativeWindowHandle
  $v = [FoundryUi.Native+RECT]::new()
  if ([FoundryUi.Native]::DwmGetWindowAttribute($hwnd, 9, [ref]$v, 16) -ne 0) { throw 'DwmGetWindowAttribute failed' }
  [pscustomobject]@{ Left = $v.Left; Top = $v.Top; Right = $v.Right; Bottom = $v.Bottom; Empty = $false }
}

function Test-FoundryBoxInside {
  <# True when a box lies fully inside a container (either may come from Get-FoundryElementBox or Get-FoundryWindowFrame).
     TolerancePx allows for rounding. An empty box is never inside. #>
  param([Parameter(Mandatory)]$Box, [Parameter(Mandatory)]$Container, [int]$TolerancePx = 2)
  if ($Box.Empty -or $Container.Empty) { return $false }
  return ($Box.Left -ge ($Container.Left - $TolerancePx)) -and ($Box.Right -le ($Container.Right + $TolerancePx)) -and
    ($Box.Top -ge ($Container.Top - $TolerancePx)) -and ($Box.Bottom -le ($Container.Bottom + $TolerancePx))
}

function Get-FoundryScrollAncestor {
  <# The nearest ancestor of an element that scrolls (it supports ScrollPattern), or $null. The element itself is not checked. #>
  param([Parameter(Mandatory)]$Element)
  $walker = [Windows.Automation.TreeWalker]::ControlViewWalker
  $node = $walker.GetParent($Element)
  while ($node -and $node.Current.ControlType.ProgrammaticName -ne 'ControlType.Window') {
    $pattern = $null
    if ($node.TryGetCurrentPattern([Windows.Automation.ScrollPattern]::Pattern, [ref]$pattern)) { return $node }
    $node = $walker.GetParent($node)
  }
  return $null
}

# Real keyboard input (SendInput), for keyboard-only drives. Every call first checks that the app's window is in the
# foreground, so keystrokes never land in another program.
Add-Type -Namespace FoundryUi -Name Keys -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct MOUSEINPUT { public int dx, dy; public uint mouseData, dwFlags, time; public IntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Sequential)] public struct KEYBDINPUT { public ushort wVk, wScan; public uint dwFlags, time; public IntPtr dwExtraInfo; }
[StructLayout(LayoutKind.Explicit)] public struct UNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
[StructLayout(LayoutKind.Sequential)] public struct INPUT { public uint type; public UNION u; }
[DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] inputs, int size);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
[DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool attach);
[DllImport("user32.dll", SetLastError = true)] static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hWnd);
[DllImport("user32.dll")] static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int index);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, System.Text.StringBuilder className, int maxCount);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, System.Text.StringBuilder text, int maxCount);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int command);
[StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
[DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
[DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT point);
[DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);
// A real click on the app's own caption makes its window the foreground window, even when the foreground lock would refuse
// SetForegroundWindow. The click is sent only when the window under the point is the app's top-level window (GA_ROOT = 2).
public static bool ClickCaption(IntPtr hWnd, int x, int y) {
  IntPtr hit = WindowFromPoint(new POINT { X = x, Y = y });
  if (hit == IntPtr.Zero || GetAncestor(hit, 2) != hWnd) return false;
  SetCursorPos(x, y);
  Send(new[] { Mouse(0x0002), Mouse(0x0004) });   // MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP at the cursor position
  return true;
}
static INPUT Mouse(uint flags) { var i = new INPUT { type = 0 }; i.u.mi = new MOUSEINPUT { dwFlags = flags }; return i; }
[DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
public static int LastActivateError;
// Windows refuses SetForegroundWindow to a background process; sharing the foreground thread's input state for the
// call is the usual workaround. When another window still holds the foreground (on windows-11-arm a WWAHost window did
// so for a whole keyboard drive, 2026-12-30), SwitchToThisWindow, the call Alt+Tab uses, activates the window without
// that lock. No input is sent to the other window.
public static bool Activate(IntPtr hWnd) {
  uint ignored;
  LastActivateError = 0;
  uint fg = GetWindowThreadProcessId(GetForegroundWindow(), out ignored), me = GetCurrentThreadId();
  bool attached = fg != 0 && fg != me && AttachThreadInput(me, fg, true);
  try { BringWindowToTop(hWnd); if (!SetForegroundWindow(hWnd)) LastActivateError = Marshal.GetLastWin32Error(); }
  finally { if (attached) AttachThreadInput(me, fg, false); }
  if (GetForegroundWindow() != hWnd) SwitchToThisWindow(hWnd, true);
  return GetForegroundWindow() == hWnd;
}
static INPUT Key(ushort vk, ushort scan, uint flags) { var i = new INPUT { type = 1 }; i.u.ki = new KEYBDINPUT { wVk = vk, wScan = scan, dwFlags = flags }; return i; }
public static void Press(ushort[] modifiers, ushort vk) {
  var list = new System.Collections.Generic.List<INPUT>();
  foreach (var m in modifiers) list.Add(Key(m, 0, 0));
  list.Add(Key(vk, 0, 0)); list.Add(Key(vk, 0, 2));
  for (int k = modifiers.Length - 1; k >= 0; k--) list.Add(Key(modifiers[k], 0, 2));
  Send(list.ToArray());
}
public static void Type(string text) {
  foreach (char c in text) Send(new[] { Key(0, c, 4), Key(0, c, 6) });   // KEYEVENTF_UNICODE (| KEYUP)
}
static void Send(INPUT[] inputs) {
  if (SendInput((uint)inputs.Length, inputs, Marshal.SizeOf(typeof(INPUT))) != inputs.Length)
    throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(), "SendInput was blocked (locked desktop or a higher-integrity window in front)");
}
'@

$script:VirtualKeys = @{
  Tab = 0x09; Enter = 0x0D; Escape = 0x1B; Space = 0x20; Left = 0x25; Up = 0x26; Right = 0x27; Down = 0x28
  Home = 0x24; End = 0x23; F6 = 0x75; A = 0x41; Shift = 0x10; Ctrl = 0x11; Alt = 0x12
}

function Get-FoundryWindowDiagnosis {
  <# One line for a failure message: the last SetForegroundWindow error and the visible top-level windows, each with its
     process, class, title and whether it is in front or topmost. Read only; it sends no input. #>
  $fgHwnd = [FoundryUi.Keys]::GetForegroundWindow()
  $rows = New-Object System.Collections.Generic.List[string]
  $windows = $script:U::RootElement.FindAll($script:Scope::Children, [Windows.Automation.Condition]::TrueCondition)
  foreach ($w in $windows) {
    $c = $w.Current
    if ($c.IsOffscreen) { continue }
    $hwnd = [IntPtr]$c.NativeWindowHandle
    $proc = Get-Process -Id $c.ProcessId -ErrorAction SilentlyContinue
    $procName = if ($proc) { $proc.ProcessName } else { '?' }
    $flags = @()
    if ($hwnd -eq $fgHwnd) { $flags += 'in front' }
    if (([FoundryUi.Keys]::GetWindowLong($hwnd, -20) -band 0x8) -ne 0) { $flags += 'topmost' }
    $rows.Add(("pid {0} {1} class '{2}' title '{3}' {4}" -f $c.ProcessId, $procName, $c.ClassName, $c.Name, ($flags -join ', ')).TrimEnd())
    if ($rows.Count -ge 12) { break }
  }
  $fgText = New-Object System.Text.StringBuilder 512; [void][FoundryUi.Keys]::GetWindowText($fgHwnd, $fgText, 512)
  $fgClass = New-Object System.Text.StringBuilder 256; [void][FoundryUi.Keys]::GetClassName($fgHwnd, $fgClass, 256)
  "last SetForegroundWindow error $([FoundryUi.Keys]::LastActivateError); foreground window class '$fgClass' title '$fgText' visible $([FoundryUi.Keys]::IsWindowVisible($fgHwnd)); visible top-level windows: " + ($rows -join ' | ')
}

# What this module closed or stopped on the way to the foreground, for a failure message.
$script:Cleared = New-Object System.Collections.Generic.List[string]

function Add-FoundryCleared([string]$Action) {
  # Also printed, so the log of a run that passed says which recovery it needed.
  $script:Cleared.Add($Action)
  Write-Host "uitest foreground recovery: $Action"
}

function Get-FoundryForegroundProcess {
  <# The process that owns the foreground window, or $null. #>
  $fgPid = [uint32]0
  [void][FoundryUi.Keys]::GetWindowThreadProcessId([FoundryUi.Keys]::GetForegroundWindow(), [ref]$fgPid)
  if (-not $fgPid) { return $null }
  Get-Process -Id $fgPid -ErrorAction SilentlyContinue
}

function Close-FoundryShellFlyout {
  <# GitHub's windows-11-arm runner: after its sign-in page and WWAHost were cleared, the Search flyout and then the Start menu
     (StartMenuExperienceHost) held the foreground, and every later mode of the drive failed (msix-package run 52878401141,
     2026-12-31). Escape closes an open Start menu or Search flyout, as it does for a person. This is the only key this module
     sends to a program other than the app: only on GitHub Actions, and only while one of those two holds the foreground.
     Returns $true when it sent Escape. #>
  if (-not $env:GITHUB_ACTIONS) { return $false }
  $proc = Get-FoundryForegroundProcess
  if (-not $proc -or $proc.ProcessName -notin @('StartMenuExperienceHost', 'SearchHost')) { return $false }
  [FoundryUi.Keys]::Press([uint16[]]@(), [uint16]$script:VirtualKeys.Escape)
  Add-FoundryCleared ("sent Escape to $($proc.ProcessName) pid $($proc.Id)")
  Start-Sleep -Seconds 1
  return $true
}

function Hide-FoundryRunnerConsole {
  <# GitHub's windows-11-arm runner opens a console window titled "C:\Windows\system32\wsl.exe" some time after sign-in. It kept
     the foreground through 20 activations and covered the app's caption (msix-package run 53012938571, 2026-12-31). Only on
     GitHub Actions, and only while a window with exactly that title holds the foreground, this minimizes it. It sends no key
     and stops no process; other consoles, such as the runner agent's, are left alone. Returns $true when it asked. #>
  if (-not $env:GITHUB_ACTIONS) { return $false }
  $hwnd = [FoundryUi.Keys]::GetForegroundWindow()
  $title = New-Object System.Text.StringBuilder 512
  [void][FoundryUi.Keys]::GetWindowText($hwnd, $title, 512)
  if ($title.ToString() -ne (Join-Path $env:SystemRoot 'system32\wsl.exe')) { return $false }
  [void][FoundryUi.Keys]::ShowWindowAsync($hwnd, 6)   # SW_MINIMIZE
  Add-FoundryCleared "minimized the runner's console window '$title'"
  Start-Sleep -Milliseconds 500
  return $true
}

function Get-FoundryShellSurface {
  <# The shell surface that holds the foreground, as a short name, or $null: the first-run sign-in page (window class
     Shell_OOBEProxy), the runner's console (title wsl.exe), or the process WWAHost, SearchHost or StartMenuExperienceHost.
     Read only; it sends no input. #>
  $hwnd = [FoundryUi.Keys]::GetForegroundWindow()
  $className = New-Object System.Text.StringBuilder 256
  [void][FoundryUi.Keys]::GetClassName($hwnd, $className, 256)
  if ($className.ToString() -eq 'Shell_OOBEProxy') { return 'first-run sign-in page' }
  $title = New-Object System.Text.StringBuilder 512
  [void][FoundryUi.Keys]::GetWindowText($hwnd, $title, 512)
  if ($title.ToString() -eq (Join-Path $env:SystemRoot 'system32\wsl.exe')) { return 'runner console' }
  $proc = Get-FoundryForegroundProcess
  if ($proc -and $proc.ProcessName -in @('WWAHost', 'SearchHost', 'StartMenuExperienceHost')) { return $proc.ProcessName }
  return $null
}

function Get-FoundryShellWaitStep {
  <# One poll of Wait-FoundryShellSettled as a pure function, so Test-FoundryShellWaitSelfTest can drive it with made-up polls.
     $Surface is the surface holding the foreground at this poll, or $null. $QuietSince is the time in seconds when the current
     quiet run began, or $null. Returns QuietSince for the next poll, and Settled once a quiet run has lasted QuietSeconds. #>
  param([AllowNull()]$QuietSince, [double]$Now, [AllowNull()][string]$Surface, [double]$QuietSeconds)
  if ($Surface) { return [pscustomobject]@{ QuietSince = $null; Settled = $false } }
  $since = if ($null -eq $QuietSince) { $Now } else { $QuietSince }
  [pscustomobject]@{ QuietSince = $since; Settled = (($Now - $since) -ge $QuietSeconds) }
}

function Wait-FoundryShellSettled {
  <# GitHub's windows-11-arm runner: a few minutes after sign-in the shell can hold the foreground (see Close-FoundryShellFlyout).
     The Search flyout and the Start menu stay until something closes them. This waits, sending no key and stopping no process,
     until no shell surface has held the foreground for QuietSeconds in a row, or TimeoutSeconds have passed. The recovery steps
     of Assert-FoundryForeground still run after it when the shell is in front. Only on GitHub Actions; elsewhere it returns at
     once. Returns Settled, WaitedSeconds and Surfaces (the surfaces seen, in order of first appearance). #>
  param([int]$QuietSeconds = 5, [int]$TimeoutSeconds = 60)
  if (-not $env:GITHUB_ACTIONS) { return [pscustomobject]@{ Settled = $true; WaitedSeconds = 0.0; Surfaces = @() } }
  $clock = [Diagnostics.Stopwatch]::StartNew()
  $quietSince = $null
  $previous = $null
  $seen = [Collections.Generic.List[string]]::new()
  while ($true) {
    $now = $clock.Elapsed.TotalSeconds
    $surface = Get-FoundryShellSurface
    if ($surface -and $surface -ne $previous) { Write-Host ('uitest shell wait: {0} holds the foreground at {1:N1} s' -f $surface, $now) }
    if ($surface -and -not $seen.Contains($surface)) { $seen.Add($surface) }
    $step = Get-FoundryShellWaitStep -QuietSince $quietSince -Now $now -Surface $surface -QuietSeconds $QuietSeconds
    $quietSince = $step.QuietSince
    $previous = $surface
    if ($step.Settled -or $now -ge $TimeoutSeconds) { break }
    Start-Sleep -Milliseconds 250
  }
  $waited = [math]::Round($clock.Elapsed.TotalSeconds, 1)
  if ($step.Settled) { Write-Host "uitest shell wait: the shell has been quiet for $QuietSeconds s (waited $waited s)" }
  else { Write-Host "uitest shell wait: the shell was not quiet for $QuietSeconds s within $waited s; recovery runs if it still holds the foreground" }
  [pscustomobject]@{ Settled = [bool]$step.Settled; WaitedSeconds = $waited; Surfaces = $seen.ToArray() }
}

function Test-FoundryShellWaitSelfTest {
  <# The shell wait's rule on made-up polls every 0.25 s, with no window read. It settles 5 s after a quiet start, 5 s after a
     surface leaves, never while a surface stays, and a surface that flickers restarts the quiet run. Returns the problems:
     an empty array when it passes. #>
  $problems = [Collections.Generic.List[string]]::new()
  function Get-SettleTime([scriptblock]$SurfaceAt) {
    $quiet = $null
    for ($t = 0.0; $t -le 60; $t += 0.25) {
      $step = Get-FoundryShellWaitStep -QuietSince $quiet -Now $t -Surface (& $SurfaceAt $t) -QuietSeconds 5
      $quiet = $step.QuietSince
      if ($step.Settled) { return $t }
    }
    return $null
  }
  $quietStart = Get-SettleTime { param($t) $null }
  if ($quietStart -ne 5) { $problems.Add("a quiet start settled at $quietStart s, not 5 s") }
  $leaves = Get-SettleTime { param($t) if ($t -lt 3) { 'SearchHost' } }
  if ($leaves -ne 8) { $problems.Add("a surface that leaves at 3 s settled at $leaves s, not 8 s") }
  $stays = Get-SettleTime { param($t) 'StartMenuExperienceHost' }
  if ($null -ne $stays) { $problems.Add("a surface that stays settled at $stays s") }
  $flicker = Get-SettleTime { param($t) if ($t -lt 2 -or ($t -ge 2.25 -and $t -lt 2.5)) { 'WWAHost' } }
  if ($flicker -ne 7.5) { $problems.Add("a surface that flickers until 2.5 s settled at $flicker s, not 7.5 s") }
  return $problems.ToArray()
}

function Stop-FoundryForegroundBlocker {
  <# GitHub's windows-11-arm runner: after its sign-in page closed, a WWAHost process (the Web Account Manager host) kept the
     foreground with no top-level window to close (msix-package runs 52653466175 and 52654505667). Only on GitHub Actions, and
     only when the foreground process is named WWAHost, SearchHost or StartMenuExperienceHost, this stops that process. The last two
     are the Search flyout and the Start menu, which Windows starts again on demand; Close-FoundryShellFlyout tries Escape first.
     Returns $true when it stopped one. #>
  if (-not $env:GITHUB_ACTIONS) { return $false }
  $proc = Get-FoundryForegroundProcess
  if (-not $proc -or $proc.ProcessName -notin @('WWAHost', 'SearchHost', 'StartMenuExperienceHost')) { return $false }
  Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
  Add-FoundryCleared ("stopped $($proc.ProcessName) pid $($proc.Id)")
  Start-Sleep -Seconds 2
  return $true
}

function Invoke-FoundryCaptionClick {
  <# Clicks the empty caption of the app's own window, which makes it the foreground window. Keys.ClickCaption sends the click
     only when the window under that point is the app's, so no other program receives input. Returns $true when it clicked. #>
  param([Parameter(Mandatory)]$App, [IntPtr]$Hwnd)
  $r = $App.Window.Current.BoundingRectangle
  if ($r.IsEmpty) { return $false }
  $x = [int]($r.X + $r.Width / 2)
  $y = [int]($r.Y + 16)
  if (-not [FoundryUi.Keys]::ClickCaption($Hwnd, $x, $y)) { return $false }
  Add-FoundryCleared ("clicked the app's caption at $x,$y")
  return $true
}

function Test-FoundryInFront {
  <# Activates the window up to 20 times, 100 ms apart, and reports whether the app's process holds the foreground. #>
  param([Parameter(Mandatory)]$App, [IntPtr]$Hwnd)
  for ($i = 0; $i -lt 20; $i++) {
    $pid2 = [uint32]0
    [void][FoundryUi.Keys]::GetWindowThreadProcessId([FoundryUi.Keys]::GetForegroundWindow(), [ref]$pid2)
    if ($pid2 -eq $App.Process.Id) { return $true }
    [void][FoundryUi.Keys]::Activate($Hwnd)
    Start-Sleep -Milliseconds 100
  }
  return $false
}

function Close-FoundryFirstRunWindow {
  <# On GitHub's windows-11-arm runner, the first sign-in page of Windows setup (a top-level window of class Shell_OOBEProxy,
     titled "Microsoft account") stays in front and holds the foreground for a whole keyboard drive (msix-package runs
     52615574257 to 52653466175). Only on GitHub Actions, where the runner owns the session, this asks that window to close
     with WM_CLOSE and returns how many it asked. Anywhere else it does nothing, so a person's own sign-in page is never closed. #>
  if (-not $env:GITHUB_ACTIONS) { return 0 }
  $asked = 0
  $windows = $script:U::RootElement.FindAll($script:Scope::Children, [Windows.Automation.Condition]::TrueCondition)
  foreach ($w in $windows) {
    $c = $w.Current
    if ($c.IsOffscreen -or $c.ClassName -ne 'Shell_OOBEProxy') { continue }
    [void][FoundryUi.Keys]::PostMessage([IntPtr]$c.NativeWindowHandle, [uint32]0x10, [IntPtr]::Zero, [IntPtr]::Zero)
    $asked++
  }
  if ($asked) { Add-FoundryCleared ("asked $asked first-run window(s) to close"); Start-Sleep -Seconds 3 }
  return $asked
}

function Assert-FoundryForeground {
  <# Brings the app window to the front and throws unless the foreground window belongs to the app's process. #>
  param([Parameter(Mandatory)]$App)
  $hwnd = [IntPtr]$App.Window.Current.NativeWindowHandle
  if (Test-FoundryInFront $App $hwnd) { return }
  # A first-run sign-in page on the ARM64 runner can hold the foreground: close it, then try once more.
  # GitHub's ARM64 runner: a first-run sign-in page, then the WWAHost process behind it, then the Search flyout and the Start menu, or a
  # console window of the image, can keep the foreground one after the other. Clear each, then try again; at most four rounds, so a new blocker cannot loop for ever.
  if ((Close-FoundryFirstRunWindow) -gt 0) { if (Test-FoundryInFront $App $hwnd) { return } }
  for ($round = 0; $round -lt 4; $round++) {
    $acted = $false
    if (Close-FoundryShellFlyout) { $acted = $true; if (Test-FoundryInFront $App $hwnd) { return } }
    if (Stop-FoundryForegroundBlocker) { $acted = $true; if (Test-FoundryInFront $App $hwnd) { return } }
    if (Hide-FoundryRunnerConsole) { $acted = $true; if (Test-FoundryInFront $App $hwnd) { return } }
    if (-not $acted) { break }
  }
  if (Invoke-FoundryCaptionClick $App $hwnd) { if (Test-FoundryInFront $App $hwnd) { return } }
  $actions = if ($script:Cleared.Count) { $script:Cleared -join '; ' } else { 'none' }
  # Name the window that holds the foreground, so a failure says what is in front of the app (for example a system dialog).
  $fgPid = [uint32]0
  [void][FoundryUi.Keys]::GetWindowThreadProcessId([FoundryUi.Keys]::GetForegroundWindow(), [ref]$fgPid)
  $fg = if ($fgPid) { Get-Process -Id $fgPid -ErrorAction SilentlyContinue } else { $null }
  $fgDesc = if ($fg) { "'$($fg.ProcessName)' pid $fgPid, main window title '$($fg.MainWindowTitle)'" } else { "pid $fgPid" }
  throw "The app window is not in the foreground; refusing to send keys to another program (foreground: $fgDesc; app pid $($App.Process.Id)). $(Get-FoundryWindowDiagnosis); actions tried: $actions"
}

function Send-FoundryKey {
  <# Presses one key with optional modifiers, e.g. Send-FoundryKey $app Tab -Shift. Waits briefly for the app to react. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Key, [switch]$Shift, [switch]$Ctrl, [switch]$Alt, [int]$SettleMs = 150)
  if (-not $script:VirtualKeys.ContainsKey($Key)) { throw "Unknown key: $Key" }
  Assert-FoundryForeground $App
  $mods = [Collections.Generic.List[uint16]]::new()
  if ($Ctrl) { $mods.Add($script:VirtualKeys.Ctrl) }; if ($Alt) { $mods.Add($script:VirtualKeys.Alt) }; if ($Shift) { $mods.Add($script:VirtualKeys.Shift) }
  [FoundryUi.Keys]::Press($mods.ToArray(), [uint16]$script:VirtualKeys[$Key])
  Start-Sleep -Milliseconds $SettleMs
}

function Send-FoundryText {
  <# Types text as Unicode key presses into whatever has keyboard focus in the app. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)][string]$Text, [int]$SettleMs = 150)
  Assert-FoundryForeground $App
  [FoundryUi.Keys]::Type($Text)
  Start-Sleep -Milliseconds $SettleMs
}

function Get-FoundryFocus {
  <# The element with keyboard focus, described for a focus-order log. InApp is false when focus left the app's process;
     ProcessName names the process that holds it (for example a shell pane), so a focus loss can be attributed. #>
  param([Parameter(Mandatory)]$App)
  $e = $script:U::FocusedElement
  if (-not $e) { return [pscustomobject]@{ InApp = $false; AutomationId = ''; Name = ''; Type = ''; Enabled = $false; Offscreen = $true; Rect = ''; ProcessName = '' } }
  $c = $e.Current
  $r = $c.BoundingRectangle
  $owner = if ($c.ProcessId) { Get-Process -Id $c.ProcessId -ErrorAction SilentlyContinue } else { $null }
  [pscustomobject]@{
    InApp = ($c.ProcessId -eq $App.Process.Id); AutomationId = $c.AutomationId; Name = $c.Name
    Type = if ($c.ControlType) { $c.ControlType.ProgrammaticName -replace '^ControlType\.', '' } else { '' }; Enabled = $c.IsEnabled; Offscreen = $c.IsOffscreen
    Rect = if ($r.IsEmpty) { '' } else { '{0},{1},{2},{3}' -f [int]$r.X, [int]$r.Y, [int]$r.Width, [int]$r.Height }
    ProcessName = if ($owner) { [string]$owner.ProcessName } else { '' }
  }
}

function Restore-FoundryFocus {
  <# Another process took keyboard focus: on windows-11-arm a shell pane appeared between two Tab presses (msix-package run
     52657651925, 2026-12-30). Brings the app's window back to the front without sending any key, and returns the focus read
     again. The caller then chooses its next key from the focus it sees, not from a count of Tab presses it made. Throws, with
     Assert-FoundryForeground's message, when the app cannot be brought back. #>
  param([Parameter(Mandatory)]$App, [int]$SettleMs = 300)
  Assert-FoundryForeground $App
  Start-Sleep -Milliseconds $SettleMs
  Get-FoundryFocus $App
}

function Invoke-FoundryFocusDrill {
  <# Test only: makes the taskbar the foreground window, which takes keyboard focus away from the app as another program does,
     and reports whether focus left the app. A drive then checks that Restore-FoundryFocus brings the app back. #>
  param([Parameter(Mandatory)]$App)
  $taskbar = $script:U::RootElement.FindFirst($script:Scope::Children, [Windows.Automation.PropertyCondition]::new($script:U::ClassNameProperty, 'Shell_TrayWnd'))
  if (-not $taskbar) { return [pscustomobject]@{ TookFocus = $false; Reason = 'no taskbar window' } }
  [void][FoundryUi.Keys]::Activate([IntPtr]$taskbar.Current.NativeWindowHandle)
  Start-Sleep -Milliseconds 500
  $after = Get-FoundryFocus $App
  [pscustomobject]@{ TookFocus = (-not $after.InApp); Reason = "focus now on '$($after.Name)' ($($after.Type), $($after.ProcessName))" }
}

function Get-FoundryTextElements {
  <# The text of a window: each ControlType Text element that has a name, is on screen and lies inside the window's frame, with
     one box per line of its text. A line's box comes from UI Automation's TextPattern, so it is as tight as the glyphs; an
     element with no TextPattern, or no line rectangles, gives its own box (Source 'element', which can be much wider than the
     text). Boxes are relative to the frame's top left, in the pixels of the PNG that Save-FoundryWindowImage writes, for
     Get-FoundryTextBackground (FoundryContrast.psm1). Duplicates by name and box are dropped. #>
  param([Parameter(Mandatory)]$App, [Parameter(Mandatory)]$Window)
  $seen = @{}
  $all = $App.Window.FindAll($script:Scope::Descendants, [Windows.Automation.Condition]::TrueCondition)
  foreach ($e in $all) {
    $c = $e.Current
    if (-not $c.ControlType -or $c.ControlType.ProgrammaticName -ne 'ControlType.Text' -or $c.IsOffscreen) { continue }
    $name = $c.Name.Trim()
    if (-not $name) { continue }
    $box = Get-FoundryElementBox $e
    if (-not (Test-FoundryBoxInside $box $Window)) { continue }
    $lineBoxes = @()
    try {
      $textPattern = $null
      if ($e.TryGetCurrentPattern([Windows.Automation.TextPattern]::Pattern, [ref]$textPattern)) {
        $rects = @($textPattern.DocumentRange.GetBoundingRectangles())
        for ($i = 0; $i + 3 -lt $rects.Count; $i += 4) {
          $line = [pscustomobject]@{
            Left = $rects[$i]; Top = $rects[$i + 1]; Right = $rects[$i] + $rects[$i + 2]; Bottom = $rects[$i + 1] + $rects[$i + 3]
            Empty = ($rects[$i + 2] -le 0 -or $rects[$i + 3] -le 0)
          }
          if (-not $line.Empty -and (Test-FoundryBoxInside $line $Window)) { $lineBoxes += $line }
        }
      }
    } catch {
      $lineBoxes = @()   # no usable text lines: the element's own box is used below
    }
    $source = 'line'
    if ($lineBoxes.Count -eq 0) { $lineBoxes = @($box); $source = 'element' }
    foreach ($b in $lineBoxes) {
      $key = '{0}|{1}|{2}|{3}|{4}' -f $name, [math]::Round($b.Left), [math]::Round($b.Top), [math]::Round($b.Right), [math]::Round($b.Bottom)
      if ($seen.ContainsKey($key)) { continue }
      $seen[$key] = $true
      [pscustomobject]@{
        Name = $name; Source = $source
        Left = [int][math]::Round($b.Left - $Window.Left); Top = [int][math]::Round($b.Top - $Window.Top)
        Right = [int][math]::Round($b.Right - $Window.Left); Bottom = [int][math]::Round($b.Bottom - $Window.Top)
      }
    }
  }
}

Export-ModuleMember -Function Start-FoundryApp, Stop-FoundryApp, Find-FoundryElement, Set-FoundryValue, Get-FoundryValue,
  Invoke-FoundryButton, Wait-FoundryText, Get-FoundryAccessibilityIssues, Save-FoundryWindowImage, Set-FoundryAppTheme, Restore-FoundryAppTheme,
  Assert-FoundryForeground, Send-FoundryKey, Send-FoundryText, Get-FoundryFocus, Maximize-FoundryWindow, Close-FoundryApp, Wait-FoundryEnabled,
  Get-FoundryElementBox, Get-FoundryWindowFrame, Test-FoundryBoxInside, Get-FoundryScrollAncestor, Get-FoundryTextElements, Restore-FoundryFocus, Invoke-FoundryFocusDrill, Wait-FoundryShellSettled, Test-FoundryShellWaitSelfTest
