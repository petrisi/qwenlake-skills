# Windows check of the desktop-ui-automation skill. Must run in an interactive desktop session: over SSH use
#   & tests/run-in-session.ps1 -Script tests/desktop-ui-automation/run-windows.ps1 -Arguments '-Out <folder>'
# Runs the ```powershell blocks of platform/windows.md verbatim (each in a new pwsh; they drive
# Calculator), then checks the text-field, keyboard, browser and pywinauto claims against a WinForms
# greeter, an HTML greeter in Edge (own persistent profile) and Notepad. Needs Python with pywinauto.
# Closes what it opens. Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "uiaskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = (Join-Path $PSScriptRoot '..\..\skills\desktop-ui-automation' | Resolve-Path).Path
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 400) { $detail = $detail.Substring($detail.Length - 400) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms
$AE = [System.Windows.Automation.AutomationElement]; $Scope = [System.Windows.Automation.TreeScope]
function Cond($prop, $value) { New-Object System.Windows.Automation.PropertyCondition ($prop, $value) }
function WaitFor($root, $cond, $where = 'Descendants', $timeout = 20) {
    $end = (Get-Date).AddSeconds($timeout)
    while ((Get-Date) -lt $end) { $e = $root.FindFirst($Scope::$where, $cond); if ($e) { return $e }; Start-Sleep -Milliseconds 200 }
    throw "not found within $timeout s: $($cond.Property.ProgrammaticName) = $($cond.Value)"
}
function Until([scriptblock]$test, $timeout = 10) { $end = (Get-Date).AddSeconds($timeout); while (-not (& $test) -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 100 }; & $test }
function CloseCalculators { $AE::RootElement.FindAll($Scope::Children, (Cond $AE::NameProperty 'Calculator')) | ForEach-Object { $_.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close() } }
CloseCalculators

Write-Output '== platform/windows.md blocks (verbatim, each in a new pwsh)'
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
$outs = @(); $i = 0
foreach ($b in $blocks) {
    $i++
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($b.Groups[1].Value))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String; $code = $LASTEXITCODE; $outs += $o
    Record "windows.md block $i runs verbatim" ($code -eq 0 -and $o -notmatch 'Exception|not found within') "exit $code $o"
    Start-Sleep 1
}
Record 'block 1: Calculator computes 7 + 2 = "Display is 9"' ($outs[0] -match 'Display is 9') $outs[0]
Record 'block 2: tree dump lists buttons with AutomationIds and patterns' ($outs[1] -match 'Button "Seven" \[num7Button\] .*Invoke') $outs[1]
Record 'Calculator windows closed again' (-not $AE::RootElement.FindFirst($Scope::Children, (Cond $AE::NameProperty 'Calculator')))

Write-Output '== text field, button, label, keyboard fallback (WinForms greeter in its own process)'
$code = @'
Add-Type -AssemblyName System.Windows.Forms
$f = New-Object System.Windows.Forms.Form; $f.Text = 'Greeter Test'; $f.Size = New-Object System.Drawing.Size 420, 220
$tb = New-Object System.Windows.Forms.TextBox; $tb.Name = 'nameField'; $tb.AccessibleName = 'Name'; $tb.Location = New-Object System.Drawing.Point 20, 20; $tb.Width = 200
$bt = New-Object System.Windows.Forms.Button; $bt.Name = 'greetButton'; $bt.Text = 'Greet'; $bt.Location = New-Object System.Drawing.Point 240, 18
$lb = New-Object System.Windows.Forms.Label; $lb.Name = 'result'; $lb.Location = New-Object System.Drawing.Point 20, 70; $lb.Width = 360
$bt.Add_Click({ $lb.Text = "Hello, $($tb.Text)!" })
$f.Controls.AddRange(@($tb, $bt, $lb)); [System.Windows.Forms.Application]::Run($f)
'@
$gp = Start-Process pwsh -ArgumentList '-NoProfile', '-WindowStyle', 'Hidden', '-EncodedCommand', ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))) -PassThru
try {
    $win = WaitFor $AE::RootElement (Cond $AE::NameProperty 'Greeter Test') Children 40
    $edit = WaitFor $win (Cond $AE::AutomationIdProperty 'nameField')
    $btn = WaitFor $win (Cond $AE::AutomationIdProperty 'greetButton')
    $res = WaitFor $win (Cond $AE::AutomationIdProperty 'result')
    Record "WinForms control Name becomes the AutomationId; AccessibleName the Name ('$($edit.Current.Name)')" ($edit.Current.Name -eq 'Name')
    $vp = $edit.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); $vp.SetValue('Ada')
    $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $r = Until { $res.Current.Name -eq 'Hello, Ada!' }
    Record "ValuePattern.SetValue + Invoke; label Name = '$($res.Current.Name)'; Value = '$($vp.Current.Value)'" ($r -and $vp.Current.Value -eq 'Ada')
    $vp.SetValue(''); $edit.SetFocus()
    $focus = Until { $edit.Current.HasKeyboardFocus } 5
    [System.Windows.Forms.SendKeys]::SendWait('Bob{+}1')
    $typed = Until { $vp.Current.Value -eq 'Bob+1' } 5
    Record "SetFocus + HasKeyboardFocus ($focus) + SendKeys with {+} typed '$($vp.Current.Value)'" ($focus -and $typed)
} finally { Stop-Process -Id $gp.Id -ErrorAction Ignore }

Write-Output '== browser content (Edge, own persistent profile)'
Set-Content greeter.html '<!doctype html><title>Greeter Page</title><label for=n>Name</label> <input id=n> <button onclick="document.getElementById(''r'').textContent=''Hello, ''+document.getElementById(''n'').value+''!''">Greet</button><p id=r></p>'
$edgeProfile = 'C:\Users\petrisi\qwenlake-test\edge-uia-profile'     # reused: a fresh profile each run costs a failed logon
$edgeExe = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
Start-Process $edgeExe -ArgumentList "--user-data-dir=$edgeProfile", '--no-first-run', '--new-window', ('file:///' + ((Resolve-Path greeter.html).Path -replace '\\', '/'))
try {
    $ewin = $null; $end = (Get-Date).AddSeconds(40)
    while (-not $ewin -and (Get-Date) -lt $end) {
        $ewin = $AE::RootElement.FindAll($Scope::Children, (Cond $AE::ClassNameProperty 'Chrome_WidgetWin_1')) | Where-Object { $_.Current.Name -like 'Greeter Page*' } | Select-Object -First 1
        if (-not $ewin) { Start-Sleep -Milliseconds 300 }
    }
    if (-not $ewin) { throw "Edge window not found; top-level Chrome windows: $(($AE::RootElement.FindAll($Scope::Children, (Cond $AE::ClassNameProperty 'Chrome_WidgetWin_1')) | ForEach-Object { $_.Current.Name }) -join ' | ')" }
    Write-Output "  info  Edge window title: '$($ewin.Current.Name)'"
    $in = WaitFor $ewin (New-Object System.Windows.Automation.AndCondition (Cond $AE::ControlTypeProperty ([System.Windows.Automation.ControlType]::Edit)), (Cond $AE::NameProperty 'Name')) Descendants 20
    $in.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('Ada')
    (WaitFor $ewin (New-Object System.Windows.Automation.AndCondition (Cond $AE::ControlTypeProperty ([System.Windows.Automation.ControlType]::Button)), (Cond $AE::NameProperty 'Greet'))).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $hello = WaitFor $ewin (New-Object System.Windows.Automation.AndCondition (Cond $AE::ControlTypeProperty ([System.Windows.Automation.ControlType]::Text)), (Cond $AE::NameProperty 'Hello, Ada!')) Descendants 10
    Record 'Edge page: Edit "Name" set, Button "Greet" invoked, Text "Hello, Ada!" read' ([bool]$hello)
} catch { Record 'Edge page automation' $false $_.Exception.Message }
finally { Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" | Where-Object CommandLine -like "*edge-uia-profile*" | ForEach-Object { Stop-Process -Id $_.ProcessId -ErrorAction Ignore } }

Write-Output '== pywinauto'
$py = @'
import io, contextlib, time
from pywinauto import Application, Desktop
def started(exe, title):
    app = Application(backend="uia").start(exe)
    try:
        app.window(title_re=title).wait("visible", timeout=8)
        return "found"
    except Exception as e:
        return "lost (%s)" % type(e).__name__
print("notepad.exe via Application.start:", started("notepad.exe", ".*Notepad"))
n = Desktop(backend="uia").window(title_re=".*Notepad"); n.wait("visible", timeout=10)
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    n.print_control_identifiers(depth=3)
print("print_control_identifiers lines:", len(buf.getvalue().splitlines()))
n.close()
print("calc.exe via Application.start:", started("calc.exe", "Calculator"))
c = Desktop(backend="uia").window(title="Calculator"); c.wait("visible", timeout=15)
for aid in ("num7Button", "plusButton", "num2Button", "equalButton"):
    c.child_window(auto_id=aid, control_type="Button").invoke()
time.sleep(0.5)
print("result:", c.child_window(auto_id="CalculatorResults").window_text())
c.close()
time.sleep(1)
print("closed:", not Desktop(backend="uia").window(title="Calculator").exists(timeout=2) and not Desktop(backend="uia").window(title_re=".*Notepad").exists(timeout=2))
'@
Set-Content pyw.py $py
$o = python pyw.py 2>&1 | Out-String
Record "pywinauto: Application.start keeps notepad.exe ('found'), loses calc.exe ('lost')" ($o -match 'notepad.exe via Application.start: found' -and $o -match 'calc.exe via Application.start: lost') $o
Record "pywinauto: Desktop(backend='uia').window + child_window(auto_id).invoke(): 7 + 2 and close" ($o -match 'result: Display is 9' -and $o -match 'closed: True' -and $o -match 'print_control_identifiers lines: [1-9]') $o

$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
