## Windows (unverified)

- JDK: `winget install Microsoft.OpenJDK.21`. Android CLI: `winget install --id Google.AndroidCLI`
  (or the command-line tools zip into `%LOCALAPPDATA%\Android\Sdk\cmdline-tools\latest`). Set
  `ANDROID_HOME` and add `platform-tools`, `emulator` and `cmdline-tools\latest\bin` to `PATH`.
- `~/.androidrc` is `%USERPROFILE%\.androidrc`. Gradle: `gradlew.bat` (or `.\gradlew` in
  PowerShell).
- Emulator acceleration: Windows Hypervisor Platform (WHPX; enable "Windows Hypervisor Platform"
  in Windows features) or the Android Emulator Hypervisor Driver (AEHD; only when Hyper-V is off).
  With Hyper-V/WSL2 on, use WHPX. VMware Workstation 15.5+ and VirtualBox 6+ run alongside
  Hyper-V (slower); older versions conflict with it.
- Phones over USB need the maker's USB driver (Google USB Driver for Pixels, Samsung/others from
  the maker) and "Allow USB debugging" on the phone.
- Long paths: keep projects in short paths (`C:\dev\myapp`); Gradle and the NDK hit the 260-char
  limit otherwise (or enable long paths in the registry/Group Policy).
- Defender scanning slows Gradle a lot: exclude the project folder, `%USERPROFILE%\.gradle` and
  the SDK (ask the user).
