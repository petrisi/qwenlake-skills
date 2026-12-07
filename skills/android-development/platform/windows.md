## Windows: install

Ask before installing. JDK 21 (any vendor: `winget install Microsoft.OpenJDK.21`, or Temurin).
Android CLI: `winget install --id Google.AndroidCLI -e`. It installs a launcher that updates
itself on first run and finds an existing SDK in `%LOCALAPPDATA%\Android\Sdk` (where Android
Studio puts it) without `ANDROID_HOME`; `android --no-metrics info` shows which. winget changes
PATH for new programs only, and Android Studio doesn't put `platform-tools` on PATH: each command
needs the first line below. `~/.androidrc` is `%USERPROFILE%\.androidrc`.

```powershell
$env:Path = "$env:LOCALAPPDATA\Android\Sdk\platform-tools;" + [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
android --no-metrics info
adb version
adb devices -l
```

## Windows: new project (SKILL.md section 3 in PowerShell)

```powershell
$env:Path = "$env:LOCALAPPDATA\Android\Sdk\platform-tools;" + [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
android --no-metrics create --name="My App" --output=myapp --application-id=com.example.myapp
Set-Location myapp
$sum = 'bbaeb2fef8710818cf0e261201dab964c572f92b942812df0c3620d62a529a01'
(Get-Content gradle\wrapper\gradle-wrapper.properties) -replace 'gradle-9\.[0-9.]*-bin\.zip', 'gradle-9.6.0-bin.zip' -replace '^distributionSha256Sum=.*', "distributionSha256Sum=$sum" | Set-Content gradle\wrapper\gradle-wrapper.properties
(Get-Content gradle\libs.versions.toml) -replace '^androidGradlePlugin = .*', 'androidGradlePlugin = "9.5.3"' | Set-Content gradle\libs.versions.toml
New-Item -ItemType File -Force app\proguard-rules.pro | Out-Null
.\gradlew --no-daemon -q wrapper --gradle-version 9.6.0 --gradle-distribution-sha256-sum $sum
.\gradlew --no-daemon -q assembleDebug
Get-ChildItem app\build\outputs\apk\debug
```

- `android create` prints "Package platforms/android-37 not found" (the package is `android-37.0`):
  harmless, the project is created.
- `gradlew wrapper` rewrites `gradlew.bat` while cmd.exe runs it, which can print a stray
  "'ur' is not recognized as an internal or external command": harmless (exit 0, the new wrapper works).
- **Always `--no-daemon` (or `.\gradlew --stop` afterwards)** when output is captured: the daemon
  keeps the command's output pipe open, so the command never finishes.
- Keep projects in short paths (`C:\dev\myapp`): Gradle and the NDK hit the 260-character limit
  otherwise. Defender scanning slows Gradle: excluding the project, `%USERPROFILE%\.gradle` and the
  SDK helps (ask the user; not measured here).

## Windows: devices and adb

- Phones over USB need an ADB driver: Device Manager shows "Android Composite ADB Interface" when
  it works (a Nokia X30 used Google's driver, "Google, Inc."; Samsung and others ship their own), a
  yellow-marked "ADB Interface" when it doesn't. Then "Allow USB debugging" on the unlocked phone.
- PowerShell 7 keeps binary output intact: `adb exec-out screencap -p > screen.png` works
  (Windows PowerShell 5.1 would corrupt it). `--pid=$(adb shell pidof -s com.example.myapp)` works
  as written.
- Instrumented test results are named after the device, with spaces
  (`TEST-Nokia X30 5G - 14.xml`): use `-LiteralPath`, and read `//testsuite` / `//testcase` with
  `[xml]`.

```powershell
$env:Path = "$env:LOCALAPPDATA\Android\Sdk\platform-tools;" + [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
Set-Location myapp
$env:ANDROID_SERIAL = (adb get-serialno)
.\gradlew --no-daemon -q installDebug
adb shell am start -W -n com.example.myapp/.MainActivity | Select-String 'Status|TotalTime'
adb logcat -d --pid=$(adb shell pidof -s com.example.myapp) | Select-Object -Last 20
adb exec-out screencap -p > screen.png
android --no-metrics layout --device=$env:ANDROID_SERIAL --flat --output=layout.json
android --no-metrics input --device=$env:ANDROID_SERIAL tap text=OK --wait=10000
adb uninstall com.example.myapp
adb uninstall com.android.cli.interact.instrumentation
```

## Windows: emulator

Not tested on Windows. The emulator needs a hypervisor: Windows Hypervisor Platform (WHPX, a
Windows feature; needs a reboot) or the Android Emulator Hypervisor Driver (AEHD, only while
Hyper-V is off). Without either, `emulator -accel-check` says "Android Emulator hypervisor driver
is not installed on this machine" (seen on a workstation running VMware Workstation without
Hyper-V). Turning on WHPX makes VMware Workstation 15.5+ run its VMs on Hyper-V (slower): ask the
user before changing either.
