---
name: android-development
description: Build, run and test native Android apps (Kotlin, Jetpack Compose) from the command line without Android Studio - SDK setup with the new Android CLI (`android`, which replaces sdkmanager) and command-line tools, current AGP/Gradle/JDK/Kotlin/SDK version combinations, creating projects, Gradle builds, headless emulators (KVM, snapshots, several at once), adb (install, logcat, shell, screenshots, UI tree, taps, port forwarding), unit tests and Jetpack Compose/Espresso UI tests on the emulator, release signing, App Bundles and bundletool, and fixing common build and install errors. Not for Flutter or React Native, desktop or web UI testing (ui-testing), or screen recordings of the desktop (screen-capture).
compatibility: Linux x86_64 with KVM (tested, plus a real phone, Android 14, over USB and Wi-Fi); JDK 17+; Android CLI 1.1, AGP 9.5, Gradle 9.6, SDK 37 as of 2026-12-06.
metadata:
  platforms: linux, windows
  requires-bins: java
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-07"
  tags: android, android sdk, android cli, sdkmanager, avdmanager, adb, emulator, avd, kvm, gradle, gradlew, agp, android gradle plugin, kotlin, jetpack compose, apk, aab, app bundle, bundletool, apksigner, keystore, signing, logcat, instrumented tests, espresso, compose ui test, compose test rule, ui test android app, testTag, r8, proguard, minsdk, targetsdk, compilesdk, install failed
  sources: "developer.android.com (AGP 9.0-9.5 release notes, About AGP compatibility table, built-in Kotlin migration, Android CLI docs, Play target API requirements), Android CLI 1.1.17123800, cmdline-tools 24.0, emulator 37.3.10, platform-tools 37.0.3, bundletool 1.18.3; all recipes tested 2026-12-06 on Ubuntu 26.04; Windows 11 (PowerShell 7, JDK 21, Android CLI from winget, Android Studio SDK, Nokia X30 over USB) tested 2026-12-07 without the emulator"
---

# Android development

## 1. Versions (tested set, 2026-12-06)

| Piece | Version | Rule |
|---|---|---|
| Android Gradle Plugin (AGP) | 9.5.3 | AGP 9.x needs JDK 17+; AGP 9.5 needs Gradle 9.6.0 and supports API ≤ 37 |
| Gradle (wrapper) | 9.6.0 | change it **before** AGP (an AGP too new for Gradle fails before `./gradlew wrapper` can run) |
| Kotlin (Compose compiler plugin) | 2.3.20 | AGP 9 compiles Kotlin itself: **no `org.jetbrains.kotlin.android` plugin** (it now errors); `org.jetbrains.kotlin.plugin.compose` is still needed |
| JDK | 21 to run Gradle; toolchain 17 | `kotlin { jvmToolchain(17) }` + foojay plugin downloads JDK 17 into `~/.gradle/jdks` |
| compileSdk / targetSdk | 37 / 36+ | Google Play: **targetSdk 36** for new apps and updates since 2026-08-31; API 37 needs AGP ≥ 9.1.1 |
| minSdk | 24 | template default |

Newer versions: AGP/Gradle/JDK table at developer.android.com/build/releases/about-agp; SDK
packages with `android sdk list --all`. Platforms now have minor versions (`platforms/android-37.0`,
`37.1`, `37.2`). Never take versions from memory or old examples: AGP 8-style build files
(`kotlinOptions`, the `kotlin-android` plugin) fail on AGP 9.

## 2. Setup without Android Studio (Linux)

```sh
sudo apt-get install -y openjdk-21-jdk-headless unzip curl
export ANDROID_HOME="$HOME/Android/Sdk"
mkdir -p "$ANDROID_HOME/cmdline-tools" && TMP=$(mktemp -d)
curl -fsSLo "$TMP/tools.zip" https://dl.google.com/android/repository/commandlinetools-linux-17093898_latest.zip
unzip -q "$TMP/tools.zip" -d "$TMP" && mv "$TMP/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
grep -qx -- '--no-metrics' ~/.androidrc 2>/dev/null || printf -- '--no-metrics\n' >> ~/.androidrc
android --no-metrics sdk install platform-tools build-tools/36.0.0 platforms/android-37.0
```

- Persist `ANDROID_HOME` and `PATH` in the shell profile. Newest tools zip:
  `curl -s https://dl.google.com/android/repository/repository2-3.xml | grep -oE 'commandlinetools-linux-[0-9]+' | sort -t- -k3 -n | tail -1`.
- The zip must end up in `cmdline-tools/latest/` or the tools can't find the SDK.
- **`android` (Android CLI)** is the new front end: `sdk install|list|update`, `create`,
  `emulator create|start|list`, `run`, `layout`, `input`, `screen`, `docs`. `sdkmanager` is now a
  shell shim that calls `android sdk`; **licences need no acceptance step** (`--licenses` prints
  "no longer needed"); AGP also installs missing build-tools/platforms itself.
- **Usage metrics**: the Android CLI collects them by default; `--no-metrics` on each call is the
  documented opt-out. `~/.androidrc` (one flag per line) is applied automatically; whether it covers
  everything (the `sdkmanager` shim calls `android` without the flag) isn't documented: pass the flag
  explicitly too.
- Ubuntu's apt `adb` (34.x) is older than platform-tools (37.x): use the SDK's.
- Linux KVM: `emulator -accel-check` must say "KVM … is installed and usable"; otherwise add the
  user to group `kvm` (log in again).

## 3. New project

```sh
android --no-metrics create --name="My App" --output=myapp --application-id=com.example.myapp
cd myapp
sed -i 's|gradle-9\.[0-9.]*-bin\.zip|gradle-9.6.0-bin.zip|; s|^distributionSha256Sum=.*|distributionSha256Sum=bbaeb2fef8710818cf0e261201dab964c572f92b942812df0c3620d62a529a01|' gradle/wrapper/gradle-wrapper.properties
sed -i 's/^androidGradlePlugin = .*/androidGradlePlugin = "9.5.3"/' gradle/libs.versions.toml
touch app/proguard-rules.pro
./gradlew --no-daemon -q wrapper --gradle-version 9.6.0 --gradle-distribution-sha256-sum bbaeb2fef8710818cf0e261201dab964c572f92b942812df0c3620d62a529a01
./gradlew -q assembleDebug && ls app/build/outputs/apk/debug/
```

- `android create --list` shows templates (`empty-activity`: Compose, Navigation 3, ViewModel,
  sample unit and UI tests). It writes `local.properties` with `sdk.dir` (never commit it).
- The template (templates package 16732273) **does not build as generated**: it pins AGP 9.0.1 /
  Gradle 9.1.0 with `compileSdk = 37` ("Failed to find target with hash string 'android-37'"),
  references a missing `proguard-rules.pro`, and its `MainScreenTest` expects "Hello Sample1!"
  where the screen shows "Hello Sample1 !". The lines above fix the first two; run the tests.
- The wrapper pins `distributionSha256Sum`: changing only the URL fails ("Verification of Gradle
  distribution failed"). Take the sum from `https://services.gradle.org/distributions/gradle-X-bin.zip.sha256`.
- First build downloads Gradle, JDK 17 and dependencies (~1-2 min on a fast line); later builds
  use `~/.gradle`. In scripts add `--no-daemon` or stop the daemon afterwards (`./gradlew --stop`).

## 4. Emulator

```sh
android --no-metrics emulator create medium_phone                       # profile; the CLI picks the image
android --no-metrics emulator start --headless medium_phone | tail -1   # blocks until booted
android --no-metrics sdk install emulator system-images/android-37.0/google_apis/x86_64
echo no | avdmanager create avd -n api37 -k "system-images;android-37.0;google_apis;x86_64" -d pixel_8
nohup emulator -avd api37 -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -port 5556 > emulator-api37.log 2>&1 &
adb -s emulator-5556 wait-for-device
until [ "$(adb -s emulator-5556 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 2; done
until adb -s emulator-5556 shell service check activity 2>/dev/null | grep -q found; do sleep 2; done
adb -s emulator-5556 shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null
for s in window_animation_scale transition_animation_scale animator_duration_scale; do adb -s emulator-5556 shell settings put global $s 0; done
adb -s emulator-5556 shell svc power stayon true
```

- The Android CLI is quickest, but chooses the image itself (here: API 36 **with Play Store**,
  ~1.5 GB extra download) and its progress output repeats every second (pipe through `tail -1`).
  Play Store images can't run `adb root`; `google_apis` images can. For a specific API level or
  root, use `avdmanager` + `emulator` as in lines 3-6.
- Boot measured: 109 s (CLI, Play image), 52 s (`google_apis`); **4-7 s** from the snapshot that
  `adb emu kill` saves (quick boot). `-no-snapshot` for a clean start.
- `adb emu kill` returns at once, but the snapshot is written until the emulator process exits
  (10 s or more): start the AVD again before that and it cold-boots. Wait for the process:
  `adb -s emulator-5556 emu kill; while ps -eo comm=,args= | awk '$1 ~ /^qemu-system/ && /-port 5556/' | grep -q .; do sleep 1; done`
- After a quick boot `sys.boot_completed` is already 1 (restored with the snapshot): also wait for
  `service check activity` as above. Once, right after a restore under heavy load, the framework
  restarted ("DeadSystemException", "Can't find service: activity"); repeat the wait if adb
  commands fail that way.
- Several emulators: different `-port` (even numbers, 5554-5584; serial = `emulator-PORT`). The same
  AVD twice needs `-read-only` on **every** instance, else the second waits ("Another emulator is
  still running").
- Headless on Linux: the emulator may switch to software rendering ("Your GPU drivers may have a
  bug"); under load a "System UI isn't responding" dialog can cover the app: dismiss it with
  `adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS`, and take screenshots
  after the app is idle (the first one may be black).
- Stop: `adb -s emulator-5556 emu kill` (saves a snapshot, see above) or `android emulator stop <name>`.

## 5. Build, install, run, debug

With more than one device every adb command needs `-s SERIAL` (or `export ANDROID_SERIAL=…`), else
"adb: more than one device/emulator".

```sh
export ANDROID_SERIAL=emulator-5556
./gradlew -q installDebug
adb shell am start -W -n com.example.myapp/.MainActivity | grep -E "Status|TotalTime"
adb logcat -d --pid="$(adb shell pidof -s com.example.myapp)" | tail -20
adb exec-out screencap -p > screen.png
android --no-metrics layout --device=$ANDROID_SERIAL --flat --output=layout.json
android --no-metrics input --device=$ANDROID_SERIAL tap text=OK --wait=10000
adb shell pm clear com.example.myapp
adb reverse tcp:8080 tcp:8080
```

- `installDebug` builds and installs; `adb install -r app.apk` installs a built APK (`-g` grants
  runtime permissions, `-d` allows a lower versionCode for debuggable apps).
- Activity name: `adb shell cmd package resolve-activity --brief com.example.myapp | tail -1`.
- Logs: `--pid` filters to the app; crashes: `adb logcat -d -b crash`; clear: `adb logcat -c`.
- **UI from scripts**: `android layout` returns JSON of the screen: a list of windows (system UI,
  the app, dialogs such as "isn't responding"), each with `content` elements (text, resource-id,
  `center` coordinates, clickable…). Use `--output=FILE`: redirected stdout also carries status
  lines ("Installing layout instrumentation server...") that break the JSON. A first launch may
  still show the splash screen: give taps `--wait`. `android input tap|text|scroll|swipe|key` take selectors
  (`text=OK`, `resource-id=…`) and wait for the element; a missing element exits 1.
  `android screen capture --annotate -o shot.png` labels elements for vision. `android layout`/`input`
  install a helper app on the device (`com.android.cli.interact.instrumentation`): on someone's
  phone, remove it afterwards (`adb uninstall com.android.cli.interact.instrumentation`). Older equivalents:
  `adb shell uiautomator dump`, `adb shell input tap X Y`.
- `adb reverse tcp:8080 tcp:8080`: the app reaches a dev server on the computer at
  `localhost:8080` (or use `10.0.2.2` from the emulator). `adb forward` is the other direction.
- App files (debug builds): `adb shell run-as com.example.myapp ls files/`.
- Screen recording: `adb shell screenrecord --time-limit 10 /sdcard/a.mp4 && adb pull /sdcard/a.mp4`.

## 6. More

- `references/testing.md` — unit tests, instrumented and Compose UI tests on the emulator, single
  tests, results, flaky-test settings.
- `references/release.md` — keystore, signing from environment variables, R8, App Bundle,
  bundletool, apksigner, versionCode, Play app signing.
- `references/troubleshooting.md` — build and install errors with their fixes: `SDK location not
  found`, `Failed to find target with hash string`, `Minimum supported Gradle version`, `Namespace not
  specified`, manifest merger `minSdkVersion`, `INSTALL_FAILED_UPDATE_INCOMPATIBLE` (signatures do
  not match), `INSTALL_FAILED_VERSION_DOWNGRADE`, `INSTALL_PARSE_FAILED_NO_CERTIFICATES`, `adbd
  cannot run as root`, `more than one device/emulator`.
