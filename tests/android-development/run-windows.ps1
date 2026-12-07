# Windows check of the android-development skill: runs the ```powershell blocks of
# platform/windows.md verbatim (each in a new pwsh, in a work folder) and checks the results.
#   pwsh tests/android-development/run-windows.ps1 [-Out <folder>]
# Needs JDK 21, the Android CLI (winget Google.AndroidCLI) and an SDK (e.g. Android Studio's). The
# device block runs only when exactly one device is connected and unlocked; it installs
# com.example.myapp and the CLI's helper app and removes both. The emulator is not covered.
# Exit 0 = all passed.
param([string]$Out = (Join-Path ([IO.Path]::GetTempPath()) "androidskill-$PID"))
$ErrorActionPreference = 'Stop'
$skill = (Join-Path $PSScriptRoot '..\..\skills\android-development' | Resolve-Path).Path
New-Item -ItemType Directory -Force $Out | Out-Null; Set-Location $Out
$script:results = @()
function Record([string]$name, [bool]$ok, [string]$detail = '') {
    $script:results += $ok
    if ($detail.Length -gt 500) { $detail = $detail.Substring($detail.Length - 500) }
    Write-Output ("  {0}  {1}{2}" -f ($(if ($ok) { 'ok  ' } else { 'FAIL' })), $name, $(if ($ok) { '' } else { "  — $detail" }))
}
$env:Path = "$env:LOCALAPPDATA\Android\Sdk\platform-tools;" + [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
$blocks = [regex]::Matches((Get-Content (Join-Path $skill 'platform\windows.md') -Raw), '```powershell\r?\n(.*?)```', 'Singleline')
Record "windows.md has the setup, project and device blocks" ($blocks.Count -eq 3)
function RunBlock($i) {
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($blocks[$i].Groups[1].Value))
    $o = pwsh -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Out = $o }
}

Write-Output '== setup block'
$r = RunBlock 0
Record 'setup block runs: android info names the SDK, adb answers' ($r.Code -eq 0 -and $r.Out -match 'sdk: ' -and $r.Out -match 'Android Debug Bridge') $r.Out

Write-Output '== new project block (create, template fixes, wrapper, assembleDebug)'
Remove-Item -Recurse -Force myapp -ErrorAction Ignore
$t = [Diagnostics.Stopwatch]::StartNew(); $r = RunBlock 1
Record ("project block runs ({0:n0} s)" -f $t.Elapsed.TotalSeconds) ($r.Code -eq 0) $r.Out
Record 'template fixed: Gradle 9.6.0, AGP 9.5.3, proguard-rules.pro' ((Select-String myapp\gradle\wrapper\gradle-wrapper.properties -Pattern 'gradle-9\.6\.0-bin') -and (Select-String myapp\gradle\libs.versions.toml -Pattern 'androidGradlePlugin = "9\.5\.3"') -and (Test-Path myapp\app\proguard-rules.pro))
Record 'debug APK built' (Test-Path myapp\app\build\outputs\apk\debug\app-debug.apk)
$o = & myapp\gradlew.bat -p myapp --version 2>&1 | Out-String
Record 'gradlew.bat still works after the wrapper rewrote it' ($o -match 'Gradle 9\.6\.0')
Record 'no Gradle daemon left running' (-not (Get-CimInstance Win32_Process -Filter "Name='java.exe'" | Where-Object CommandLine -match 'GradleDaemon'))

Write-Output '== device block'
$devs = @(adb devices | Select-String "`tdevice$")
$locked = if ($devs.Count -eq 1) { (adb shell dumpsys window | Select-String 'isKeyguardShowing=true') -ne $null } else { $true }
if ($devs.Count -ne 1 -or $locked) {
    Write-Output "  skip  device block: $($devs.Count) device(s), locked=$locked"
} else {
    $r = RunBlock 2
    Record 'device block runs (install, launch, logcat, screencap, layout, tap, uninstall)' ($r.Code -eq 0 -and $r.Out -match 'Status: ok') $r.Out
    $png = [IO.File]::ReadAllBytes((Join-Path $Out 'myapp\screen.png'))
    Record "screencap through PowerShell redirection is a valid PNG ($($png.Length) bytes)" (($png[0..7] -join ',') -eq '137,80,78,71,13,10,26,10')
    Record 'layout.json lists the OK button' ((Get-Content myapp\layout.json -Raw) -match '"OK"')
    Record 'nothing left on the device' (-not ((adb shell pm list packages) -match 'com\.example\.myapp|cli\.interact'))
}

$okn = ($script:results | Where-Object { $_ }).Count
Write-Output "checks: $okn ok, $($script:results.Count - $okn) failed   (outputs: $Out)"
exit $(if ($script:results -contains $false) { 1 } else { 0 })
