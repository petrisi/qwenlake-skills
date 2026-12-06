## Windows: UI Automation (not yet verified on a Windows machine)

Windows exposes every standard app (Win32, WinForms, WPF, UWP/WinUI, Electron with accessibility)
through **UI Automation (UIA)**: elements with ControlType (Button, Edit, Text, CheckBox, MenuItem,
Window), Name, AutomationId (stable, set by developers: prefer it) and patterns (Invoke, Value,
Toggle, SelectionItem, ExpandCollapse).

Explore with **Accessibility Insights for Windows** (`winget install Microsoft.AccessibilityInsights`)
or `inspect.exe` from the Windows SDK. WinAppDriver is unmaintained: don't start new work on it.

PowerShell (no installs; Windows PowerShell 5.1 or PowerShell 7 on Windows):

```powershell
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$A = [System.Windows.Automation.AutomationElement]; $TS = [System.Windows.Automation.TreeScope]
$P = [System.Windows.Automation.PropertyCondition]
function Find($root, $name, $type) {
  $c = New-Object System.Windows.Automation.AndCondition(
    (New-Object $P ($A::NameProperty, $name)),
    (New-Object $P ($A::ControlTypeProperty, $type)))
  $root.FindFirst($TS::Descendants, $c)
}
$p = Start-Process calc.exe -PassThru; Start-Sleep 2      # better: poll until the window exists
$win = $A::RootElement.FindFirst($TS::Children, (New-Object $P ($A::NameProperty, 'Calculator')))
$seven = Find $win 'Seven' ([System.Windows.Automation.ControlType]::Button)
$seven.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
# Text field: $edit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Ada')
# Read:       $label.Current.Name     Wait: loop with Start-Sleep -Milliseconds 200 and a deadline
```

Python: `pip install pywinauto`, then
`app = Application(backend="uia").start("notepad.exe"); dlg = app.window(title_re=".*Notepad")`;
`dlg.child_window(title="Save", control_type="Button").click()`; `dlg.print_control_identifiers()`
dumps the tree; `.wait("visible", timeout=10)` waits. C#/.NET: FlaUI (`FlaUI.UIA3`).

Notes: Calculator's button names are words ("Seven", "Plus") and localized; elevated (admin) apps
cannot be automated from a non-elevated process; UIA needs an interactive desktop session (not
SSH or a service); Electron apps may need `--force-renderer-accessibility`.
