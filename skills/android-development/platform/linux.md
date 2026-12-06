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
- Phones over USB: the user needs access to the USB device. In a local desktop session this usually
  works without extra rules: libmtp's udev rules recognise the phone as an MTP device and systemd's
  `uaccess` gives the logged-in user access (tested: Nokia X30 5G, Android 14, Ubuntu 26.04). Over
  SSH (no seat), or for devices libmtp doesn't know, `adb devices` shows "no permissions (missing
  udev rules?)": install `android-sdk-platform-tools-common` (Debian/Ubuntu udev rules) or add a
  rule for the vendor ID, be in group `plugdev`, replug.
- First connection: the phone asks "Allow USB debugging?" for this computer's key (unlock it and
  allow); until then `adb devices` shows `unauthorized`.
- Wireless debugging (Android 11+): Developer options → Wireless debugging (tap the text, not the
  switch) → Pair device with pairing code. `adb pair IP:PORT CODE`; the connect port differs from the
  pairing port: `adb mdns services` lists it (`_adb-tls-connect`), then `adb connect IP:PORT`. After
  pairing, adb also connects by itself through mDNS, so one phone can appear **three times** in
  `adb devices` (USB serial, `IP:PORT`, `adb-…._adb-tls-connect._tcp`): use `-s`. Measured: a 12 MB
  install over Wi-Fi took 1 s. Turn wireless debugging off afterwards; "Paired devices" on the
  phone lists computers to forget.
- Emulator processes: find them by executable name (`ps -eo pid,comm,args | awk '$2 ~ /^qemu-system/'`);
  `pkill -f PATTERN` can match the shell running the command itself.
