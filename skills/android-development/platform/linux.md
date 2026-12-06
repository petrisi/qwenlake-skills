## Linux: install

| Family | JDK | Notes |
|---|---|---|
| Debian, Ubuntu | `openjdk-21-jdk-headless` | `adb` from apt is older than the SDK's platform-tools: don't use it; `google-android-cmdline-tools-*-installer` packages exist but lag |
| Fedora | `java-21-openjdk-devel` | |
| Arch | `jdk21-openjdk` | AUR `android-sdk-cmdline-tools-latest` |

Ask before installing. The SDK lives in the user's home (`~/Android/Sdk`, ~7 GB with one emulator
image); Gradle caches and downloaded JDKs in `~/.gradle`.

## Linux: KVM and devices

- Emulator speed needs KVM: `ls -l /dev/kvm`, user in group `kvm`; inside a VM, nested
  virtualisation must be enabled on the host. Without KVM x86_64 images are unusably slow.
- Phones over USB: the user needs access to the USB device. "no permissions (missing udev rules?)"
  in `adb devices` → install the `android-sdk-platform-tools-common` package (Debian/Ubuntu udev
  rules) or add a rule for the vendor ID, and be in group `plugdev`; then replug.
- Wireless debugging (Android 11+): on the phone Developer options → Wireless debugging → Pair
  device with pairing code; `adb pair IP:PORT CODE`, then `adb connect IP:PORT` (a different port).
- Emulator processes: find them by executable name (`ps -eo pid,comm,args | awk '$2 ~ /^qemu-system/'`);
  `pkill -f PATTERN` can match the shell running the command itself.
