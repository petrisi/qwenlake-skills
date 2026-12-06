# Release builds, signing, App Bundles

## Keystore and signing (secrets never in the repository)

```sh
mkdir -p ~/keys && keytool -genkeypair -keystore ~/keys/myapp-upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=My Name"   # asks for the password
```

Back the keystore and passwords up outside the repository: an app signed with a lost key can't be
updated (with Play app signing only the *upload* key is yours and can be reset through Google).

```kotlin
// app/build.gradle.kts, inside android { }
signingConfigs {
  create("release") {
    storeFile = System.getenv("SIGNING_STORE_FILE")?.let { file(it) }
    storePassword = System.getenv("SIGNING_STORE_PASSWORD")
    keyAlias = System.getenv("SIGNING_KEY_ALIAS")
    keyPassword = System.getenv("SIGNING_KEY_PASSWORD")
  }
}
buildTypes {
  release {
    signingConfig = signingConfigs.getByName("release")
    isMinifyEnabled = true        // R8: shrink and obfuscate code
    isShrinkResources = true
    proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
  }
}
```

## Build and check

```sh
cd myapp
export SIGNING_STORE_FILE=$HOME/keys/myapp-upload.jks SIGNING_KEY_ALIAS=upload
read -rs -p "Keystore password: " SIGNING_STORE_PASSWORD; echo; export SIGNING_STORE_PASSWORD SIGNING_KEY_PASSWORD=$SIGNING_STORE_PASSWORD
./gradlew -q bundleRelease assembleRelease
ls -l app/build/outputs/bundle/release/ app/build/outputs/apk/release/
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --print-certs app/build/outputs/apk/release/app-release.apk | head -2
```

- `bundleRelease` → `.aab` for Google Play; `assembleRelease` → `.apk` for direct installs.
  Measured: debug APK 11.9 MB, release APK with R8 1.0 MB (template app).
- AGP 9 **fails when a listed ProGuard file is missing** ("Supplied proguard configuration does
  not exist"): keep `app/proguard-rules.pro` (may be empty).
- R8 removes code it thinks is unused: reflection, JSON models and JNI may need `-keep` rules;
  test the *release* build, not only debug. Stack traces from release builds:
  `retrace mapping.txt trace.txt` (`app/build/outputs/mapping/release/mapping.txt`).
- In scripts, take passwords from the environment or a secret store; never echo them into logs.

## Test an App Bundle locally (bundletool)

```sh
V=$(curl -sSf https://api.github.com/repos/google/bundletool/releases/latest | python3 -c "import json,sys; print(json.load(sys.stdin)['tag_name'])")
curl -sSfLo bundletool.jar "https://github.com/google/bundletool/releases/download/$V/bundletool-all-$V.jar"
java -jar bundletool.jar build-apks --bundle=app/build/outputs/bundle/release/app-release.aab --output=app.apks --connected-device --ks="$SIGNING_STORE_FILE" --ks-key-alias=upload --ks-pass=file:<(printf %s "$SIGNING_STORE_PASSWORD") --overwrite
java -jar bundletool.jar install-apks --apks=app.apks
```

bundletool takes passwords only as `pass:VALUE` (visible in the process list) or `file:PATH`; the
process substitution above hands it the variable as a file without writing one to disk.
`--connected-device` builds only the split APKs for the device attached (set `ANDROID_SERIAL` with
several). Without it, all splits are built (`--mode=universal` gives one big APK).

## Versions and Play

- Raise `versionCode` (integer) for every upload; `versionName` is the visible string.
- Google Play: AAB only; **targetSdk 36** required for new apps and updates (2026); Play app
  signing re-signs with Google's key: you keep the *upload* key. Upload through Play Console or
  the Play Developer API (e.g. fastlane `supply`) with a service account.
- Debug and release are signed with different keys: one can't be installed over the other
  (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`); uninstall first.
