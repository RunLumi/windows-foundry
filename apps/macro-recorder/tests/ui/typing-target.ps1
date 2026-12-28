<#
Synthetic target window for no-keystrokes.ps1. A plain WPF window with a text box (AutomationId NotesBox) and an Approve
button (AutomationId ApproveButton). It is topmost, so the app's recorded click reads the button under the pointer even when
the app is maximized behind it. Nothing typed here is saved. It closes itself after -LifetimeSeconds, so it cannot outlive
a drive that stopped early. Started by the drive with: powershell.exe -STA -File typing-target.ps1 -Title <title>.
#>
param([Parameter(Mandatory)][string]$Title, [int]$LifetimeSeconds = 240)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$window = [Windows.Window]::new()
$window.Title = $Title
$window.Width = 520
$window.Height = 260
$window.WindowStartupLocation = 'Manual'
$window.Left = 40
$window.Top = 40
$window.Topmost = $true
$panel = [Windows.Controls.StackPanel]::new()
$panel.Margin = '16'
$window.Content = $panel
$label = [Windows.Controls.TextBlock]::new()
$label.Text = 'Synthetic target for the keystroke check. Nothing typed here is saved.'
$label.TextWrapping = 'Wrap'
[void]$panel.Children.Add($label)
$notes = [Windows.Controls.TextBox]::new()
$notes.Margin = '0,12,0,12'
$notes.Height = 32
[Windows.Automation.AutomationProperties]::SetName($notes, 'Notes')
[Windows.Automation.AutomationProperties]::SetAutomationId($notes, 'NotesBox')
[void]$panel.Children.Add($notes)
$approve = [Windows.Controls.Button]::new()
$approve.Content = 'Approve'
$approve.Width = 150
$approve.Height = 40
$approve.HorizontalAlignment = 'Left'
[Windows.Automation.AutomationProperties]::SetAutomationId($approve, 'ApproveButton')
[void]$panel.Children.Add($approve)
$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromSeconds($LifetimeSeconds)
$timer.Add_Tick({ $timer.Stop(); $window.Close() }.GetNewClosure())
$timer.Start()
[void]$window.ShowDialog()
