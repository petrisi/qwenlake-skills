## Windows: UI Automation

Windows exposes standard apps (Win32, WinForms, WPF, UWP/WinUI, Chromium browsers and Electron)
through **UI Automation (UIA)**: elements with ControlType (Button, Edit, Text, CheckBox, MenuItem,
Window), Name, AutomationId (stable and not translated: prefer it) and patterns (Invoke, Value,
Toggle, SelectionItem, ExpandCollapse, Window).

Only in the interactive desktop session: over SSH or from a service the tree is just empty (no
error). Explore with **Accessibility Insights for Windows** (from accessibilityinsights.io) or
`inspect.exe` from the Windows SDK, or with the dump below. WinAppDriver is unmaintained.

PowerShell 7 needs no installs. Each shell command is a new PowerShell, so a command must define the
helpers it uses. Variable names ignore case: `$p` and `$P` are the same variable.

```powershell
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]; $Scope = [System.Windows.Automation.TreeScope]
function Cond($prop, $value) { New-Object System.Windows.Automation.PropertyCondition ($prop, $value) }
function WaitFor($root, $cond, $where = 'Descendants', $timeout = 10) {
    $end = (Get-Date).AddSeconds($timeout)
    while ((Get-Date) -lt $end) { $e = $root.FindFirst($Scope::$where, $cond); if ($e) { return $e }; Start-Sleep -Milliseconds 200 }
    throw "not found within $timeout s: $($cond.Property.ProgrammaticName) = $($cond.Value)"
}
Start-Process calc.exe            # a launcher: the window belongs to another process (ApplicationFrameHost)
$win = WaitFor $AE::RootElement (Cond $AE::NameProperty 'Calculator') Children
foreach ($id in 'num7Button', 'plusButton', 'num2Button', 'equalButton') {
    (WaitFor $win (Cond $AE::AutomationIdProperty $id)).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
$res = WaitFor $win (Cond $AE::AutomationIdProperty 'CalculatorResults')
$end = (Get-Date).AddSeconds(5); while ($res.Current.Name -ne 'Display is 9' -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100 }
$res.Current.Name                 # Display is 9
$win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
```

Exploring: dump a window's tree (ControlType, Name, AutomationId, patterns), here Calculator's:

```powershell
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
$AE = [System.Windows.Automation.AutomationElement]; $Walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
function Dump($e, $depth = 0, $max = 6) {
    if ($depth -gt $max) { return }
    $c = $e.Current; $pats = ($e.GetSupportedPatterns() | ForEach-Object { $_.ProgrammaticName -replace 'PatternIdentifiers.Pattern' }) -join ','
    '{0}{1} "{2}" [{3}] {4}' -f ('  ' * $depth), $c.ControlType.ProgrammaticName.Replace('ControlType.', ''), $c.Name, $c.AutomationId, $pats
    for ($ch = $Walker.GetFirstChild($e); $ch; $ch = $Walker.GetNextSibling($ch)) { Dump $ch ($depth + 1) $max }
}
Start-Process calc.exe
$cond = New-Object System.Windows.Automation.PropertyCondition ($AE::NameProperty, 'Calculator')
for ($n = 0; $n -lt 50 -and -not ($win = $AE::RootElement.FindFirst('Children', $cond)); $n++) { Start-Sleep -Milliseconds 200 }
Dump $win | Select-Object -First 60
$win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
```

- **Text fields**: `$edit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Ada')`;
  read with `.Current.Value` of that pattern, or `$label.Current.Name`.
- **Keyboard fallback** (no Value pattern): `$edit.SetFocus()`, check
  `$edit.Current.HasKeyboardFocus`, then `Add-Type -AssemblyName System.Windows.Forms;
  [System.Windows.Forms.SendKeys]::SendWait('Ada{ENTER}')` (`+`, `^`, `%`, `~`, `{}` `()` are special:
  wrap them in braces, e.g. `{+}`). Input goes to whatever has focus.
- Browsers and Electron: the page's fields and buttons appear in the tree under the browser window
  (Edge: role Edit/Button/Text with the page's labels and texts); Electron apps may need
  `--force-renderer-accessibility`. Match browser window titles by prefix: Edge appends the
  profile and other tabs ("Greeter Page and 1 more page - Profile 1 - Microsoft Edge").
- **Edge or Chrome with a new profile costs one failed Windows logon** (Chromium tests the account
  for a blank password), and the default policy locks the account after 10 in 10 minutes, which
  also cuts off SSH. Start test browsers with one reused `--user-data-dir`.
- Elevated (admin) apps can't be automated from a non-elevated process (not tested here).

Python: `python -m pip install --user pywinauto`. `Application(backend="uia").start("notepad.exe")`
then `app.window(title_re=".*Notepad")` works, but for apps whose `.exe` only launches another
process (`calc.exe` and other Store apps) it loses the window: attach through the desktop instead,
`Desktop(backend="uia").window(title="Calculator")`, then `.wait("visible", timeout=10)`,
`.child_window(auto_id="num7Button", control_type="Button").invoke()`, `.window_text()`,
`.print_control_identifiers(depth=3)`, `.close()`. C#/.NET: FlaUI (`FlaUI.UIA3`, not tested here).
