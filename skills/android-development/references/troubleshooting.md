# Build and install errors

Read the first "What went wrong" block of Gradle's output; `--stacktrace` only when that isn't
enough. Messages were reproduced with the tested versions (SKILL.md section 1) except those marked
(not reproduced).

## Build

| Message | Cause | Fix |
|---|---|---|
| `SDK location not found. Define a valid SDK location with an ANDROID_HOME environment variable or by setting the sdk.dir path in your project's local properties file` | no `ANDROID_HOME`, no `local.properties` | `export ANDROID_HOME=$HOME/Android/Sdk` or `echo "sdk.dir=$HOME/Android/Sdk" > local.properties` |
| `Failed to find target with hash string 'android-37'` | AGP too old to fetch the platform for `compileSdk` (API 37 needs AGP ≥ 9.1.1; AGP 9.0.1 fails while `platforms/android-37.0` isn't installed, and builds once it is) | upgrade AGP (Gradle first), or `android sdk install platforms/android-37.0` |
| `Minimum supported Gradle version is 9.6.0. Current version is 9.1.0.` | AGP raised without the wrapper | set `distributionUrl` + `distributionSha256Sum` in `gradle/wrapper/gradle-wrapper.properties` |
| `Verification of Gradle distribution failed!` | URL changed, checksum not | take the `.sha256` from services.gradle.org |
| `The 'org.jetbrains.kotlin.android' plugin is no longer required for Kotlin support since AGP 9.0.`, or with a version in the plugin request: `… plugin is already on the classpath with an unknown version, so compatibility cannot be checked` | AGP 8-style build file | remove that plugin (and `kotlinOptions {}` → `kotlin { compilerOptions { } }`) |
| `Namespace not specified` | `android { namespace = … }` missing | add it (the package of `R` and `BuildConfig`) |
| `uses-sdk:minSdkVersion 19 cannot be smaller than version 23 declared in library …` | a dependency needs a higher minSdk | raise `minSdk` |
| `Supplied proguard configuration does not exist: …/proguard-rules.pro` | AGP 9 fails on missing rule files | create the file (may be empty) or remove it from `proguardFiles` |
| `There were failing tests. See the report at: …` | instrumented test failed | read the XML in `app/build/outputs/androidTest-results/` |
| `NoSuchFileException: …/android.jar` naming an SDK path that no longer exists | a stale Gradle build-cache entry after SDK folders were moved or reinstalled (survives `--rerun-tasks` and `--stop`) | build once with `--no-build-cache` |
| `Java heap space` / `Daemon … disappeared` (not reproduced) | Gradle out of memory | `org.gradle.jvmargs=-Xmx4g` in `gradle.properties`; `./gradlew --stop` |

## adb and install

| Message | Cause | Fix |
|---|---|---|
| `adb: more than one device/emulator` | several devices connected | `adb -s SERIAL …` or `export ANDROID_SERIAL=…` |
| `adb: no devices/emulators found` (not reproduced) | nothing connected/booted | start an emulator; phone: USB debugging on, cable with data |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE: Existing package … signatures do not match newer version` | installed copy signed with another key (debug vs release, another computer's debug key) | `adb uninstall com.example.myapp` (deletes its data) |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | lower `versionCode` than installed | `adb install -r -d` (debuggable apps only) or uninstall |
| `INSTALL_FAILED_NO_MATCHING_ABIS` (not reproduced) | native libraries for a CPU the device lacks | check `adb shell getprop ro.product.cpu.abilist`: x86_64 system images from API 30 list `arm64-v8a` too (ARM translation), so arm64-only apps usually install there; older images and some devices don't |
| `INSTALL_FAILED_INSUFFICIENT_STORAGE` (not reproduced) | emulator disk full | `emulator -avd NAME -wipe-data`, or a bigger `disk.dataPartition.size` in the AVD's `config.ini` |
| `adbd cannot run as root in production builds` | Play Store system image or a phone | `google_apis` image, or `run-as` for debuggable apps |
| `INSTALL_PARSE_FAILED_NO_CERTIFICATES` | unsigned APK (e.g. release without signingConfig) | sign it (references/release.md) |
