#!/usr/bin/env python3
"""Run the android-development skill's sh blocks verbatim (sections 3-5, references) on this host,
then trigger every documented error and check its message.
Usage: tests/android-development/run.py [outdir]    (exit 0 = all passed)

Needs: the SDK at ~/Android/Sdk set up as in SKILL.md section 2 (tests/android-development/clean-room.sh
checks that section in a container), KVM, ~25 GB free. Stops running emulators and deletes the AVDs
named medium_phone and api37. Substitutions (non-interactive, nothing written outside outdir):
~/keys -> outdir/keys, keytool gets -storepass/-keypass, the `read` password prompt is replaced
by preset variables.
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SKILL = Path(__file__).resolve().parents[2] / "skills" / "android-development"
out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
out.mkdir(parents=True, exist_ok=True)
SDK = Path.home() / "Android/Sdk"
ENV = dict(os.environ, ANDROID_HOME=str(SDK), PATH=f"{SDK}/cmdline-tools/latest/bin:{SDK}/platform-tools:{SDK}/emulator:" + os.environ["PATH"])
ENV.pop("ANDROID_SERIAL", None)
PW = "test-pass-123"
results = []


def sh(cmd, cwd=out, check=True, env=None, timeout=1800):
    r = subprocess.run(["bash", "-c", cmd], cwd=cwd, capture_output=True, text=True, env=env or ENV, timeout=timeout)
    if check and r.returncode != 0:
        raise RuntimeError(f"{cmd}\n{r.stdout[-2000:]}{r.stderr[-2000:]}")
    return r


def record(name, ok, detail=""):
    results.append(bool(ok))
    print(f"  {'ok  ' if ok else 'FAIL'}  {name}{'' if ok else '  — ' + str(detail)[-500:]}", flush=True)


def blocks(md):
    return re.findall(r"```sh\n(.*?)```", md.read_text(), re.S)


def subst(b):
    b = b.replace("~/keys", str(out / "keys")).replace("$HOME/keys", str(out / "keys"))
    b = b.replace('-dname "CN=My Name"', f'-dname "CN=My Name" -storepass {PW} -keypass {PW}')
    b = re.sub(r"^read -rs .*$", f"export SIGNING_STORE_PASSWORD={PW} SIGNING_KEY_PASSWORD={PW}", b, flags=re.M)
    return b


def run_block(name, b, cwd=out, env=None):
    r = sh("set -e\n" + subst(b), cwd, check=False, env=env)
    record(f"{name} runs verbatim", r.returncode == 0, r.stderr[-1500:] or r.stdout[-1500:])
    return r


def junit(path):
    tests = fails = 0
    for f in Path(path).rglob("*.xml"):
        t = f.read_text()
        m = re.search(r'tests="(\d+)"[^>]*failures="(\d+)"', t)
        if m:
            tests += int(m[1])
            fails += int(m[2])
    return tests, fails


# --- clean state: stop emulators, remove AVDs from earlier runs
sh("for s in $(adb devices | awk '/^emulator-/{print $1}'); do adb -s $s emu kill; done; sleep 10", check=False)
sh("avdmanager delete avd -n medium_phone; avdmanager delete avd -n api37", check=False)
app = out / "myapp"
S = blocks(SKILL / "SKILL.md")

print("== SKILL.md section 3: new project", flush=True)
r = run_block("section 3", S[1])
apk = app / "app/build/outputs/apk/debug/app-debug.apk"
cat = (app / "gradle/libs.versions.toml").read_text()
record("debug APK built with AGP 9.5.3 / Gradle 9.6.0", apk.exists() and 'androidGradlePlugin = "9.5.3"' in cat and "gradle-9.6.0-bin.zip" in (app / "gradle/wrapper/gradle-wrapper.properties").read_text())
record("no kotlin-android plugin in the template (AGP 9 built-in Kotlin)", "kotlin.android" not in (app / "app/build.gradle.kts").read_text() and "org.jetbrains.kotlin.android" not in cat)

print("== SKILL.md section 4: emulators", flush=True)
r = run_block("section 4", S[2])
devs = sh("adb devices").stdout
record("two emulators running (CLI + avdmanager)", "emulator-5554\tdevice" in devs and "emulator-5556\tdevice" in devs, devs)
img = (Path.home() / ".android/avd/medium_phone.avd/config.ini").read_text()
record("CLI picked an image itself (Play Store)", "google_apis_playstore" in img, img[:300])
root = sh("adb -s emulator-5556 root; sleep 3; adb -s emulator-5556 shell id", check=False).stdout
record("adb root works on the google_apis image", "uid=0(root)" in root, root)
noroot = sh("adb -s emulator-5554 root", check=False)
record("(claim) Play image: 'adbd cannot run as root in production builds'", "cannot run as root in production builds" in noroot.stdout + noroot.stderr)
anim = sh("adb -s emulator-5556 shell settings get global window_animation_scale").stdout.strip()
record(f"animations off ({anim})", anim in ("0", "0.0"))
sh("adb -s emulator-5556 emu kill; while ps -eo comm=,args= | awk '$1 ~ /^qemu-system/ && /-port 5556/' | grep -q .; do sleep 1; done", check=False)
t0 = time.time()
sh("nohup emulator -avd api37 -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -port 5556 > emulator-api37b.log 2>&1 & adb -s emulator-5556 wait-for-device; "
   "until [ \"$(adb -s emulator-5556 shell getprop sys.boot_completed | tr -d '\\r')\" = 1 ]; do sleep 1; done", timeout=600)
record(f"(claim) snapshot quick boot {time.time() - t0:.0f} s (< 30 s)", time.time() - t0 < 30)

print("== SKILL.md section 5: build, install, run", flush=True)
r = run_block("section 5", S[3], cwd=app)
pid = sh("adb -s emulator-5556 shell pidof -s com.example.myapp", check=False).stdout.strip()
# the block ends with `pm clear`, which stops the app: am start's status or a live process both count
record(f"app started (am start Status ok: {'Status: ok' in r.stdout}; pid {pid or '-'})", "Status: ok" in r.stdout or pid.isdigit(), r.stdout)
png = app / "screen.png"
record("screenshot is a PNG", png.exists() and png.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n")
try:
    wins = json.loads((app / "layout.json").read_text())
    els = [e for w in wins if w.get("package") == "com.example.myapp" for e in w.get("content", [])]
except Exception as e:
    wins, els = [], [{"error": str(e)}]
record("android layout --output: valid JSON, app window lists OK with a center", any(e.get("text") == "OK" and "center" in e for e in els), els[:4])
rev = sh("adb -s emulator-5556 reverse --list").stdout
record("adb reverse active", "tcp:8080" in rev, rev)
miss = sh("android --no-metrics input --device=emulator-5556 tap text=NoSuchButton --wait=1000", check=False)
record("(claim) tap on a missing element exits 1", miss.returncode == 1, miss.returncode)
more = sh("adb shell true", check=False)
record("(claim) 'adb: more than one device/emulator'", "more than one device/emulator" in more.stderr, more.stderr)

print("== references/testing.md", flush=True)
# apply the counter example from testing.md to the template app, fix the template's own test
ms = next(app.rglob("ui/main/MainScreen.kt"))
src = ms.read_text()
old = 'Button(\n        modifier = Modifier.padding(24.dp, 24.dp),\n        onClick = { /* Button clicked */ }\n      ) {\n        Text("OK")\n      }'
assert old in src, "template MainScreen changed"
src = src.replace(old, 'var count by rememberSaveable { mutableIntStateOf(0) }\n      Button(\n        modifier = Modifier.padding(24.dp, 24.dp).testTag("ok"),\n        onClick = { count++ }\n      ) {\n        Text("OK")\n      }\n      Text("Clicked $count times", modifier = Modifier.testTag("count"))')
src = src.replace("import androidx.compose.material3.Button", "import androidx.compose.material3.Button\nimport androidx.compose.runtime.getValue\nimport androidx.compose.runtime.setValue\nimport androidx.compose.runtime.mutableIntStateOf\nimport androidx.compose.runtime.saveable.rememberSaveable\nimport androidx.compose.ui.platform.testTag")
ms.write_text(src)
record("counter example applied to MainScreen.kt", "count++" in src and 'testTag("count")' in src)
mt = next(app.rglob("ui/main/MainScreenTest.kt"))
mt.write_text(mt.read_text().replace('"Hello $it!"', '"Hello $it !"'))
(mt.parent / "CounterTest.kt").write_text("""package com.example.myapp.ui.main

import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import com.example.myapp.MainActivity
import org.junit.Rule
import org.junit.Test

class CounterTest {
  @get:Rule val rule = createAndroidComposeRule<MainActivity>()
  @Test fun okCountsClicks() {
    rule.onNodeWithTag("count").assertTextEquals("Clicked 0 times")
    rule.onNodeWithTag("ok").performClick()
    rule.onNodeWithTag("ok").performClick()
    rule.onNodeWithTag("count").assertTextEquals("Clicked 2 times")
  }
}
""")
T = blocks(SKILL / "references/testing.md")
env1 = dict(ENV, ANDROID_SERIAL="emulator-5556")
r = run_block("testing block 1", T[0], env=env1)
ut = junit(app / "app/build/test-results/testDebugUnitTest")
it = junit(app / "app/build/outputs/androidTest-results/connected/debug")
record(f"unit tests {ut[0]} run, {ut[1]} failed; CounterTest {it[0]} run, {it[1]} failed", ut[0] > 0 and ut[1] == 0 and it[0] == 1 and it[1] == 0)
gone = sh("adb -s emulator-5556 shell pm list packages com.example.myapp").stdout.strip()
record("(claim) connectedDebugAndroidTest uninstalls the app", gone == "", gone)
full = sh("./gradlew -q connectedDebugAndroidTest", cwd=app, env=env1, check=False)
it2 = junit(app / "app/build/outputs/androidTest-results/connected/debug")
record(f"fixed template test + CounterTest pass ({it2[0]} run, {it2[1]} failed)", full.returncode == 0 and it2[1] == 0, full.stderr[-500:])

print("== references/release.md", flush=True)
R = blocks(SKILL / "references/release.md")
run_block("release block 1 (keystore)", R[0])
bg = app / "app/build.gradle.kts"
g = bg.read_text()
kt = re.search(r"```kotlin\n// app/build.gradle.kts, inside android \{ \}\n(.*?)```", (SKILL / "references/release.md").read_text(), re.S)[1]
g = re.sub(r"  buildTypes \{\n    release \{\n.*?\n    \}\n  \}\n", lambda m: "\n".join("  " + x if x else x for x in kt.splitlines()) + "\n", g, count=1, flags=re.S)
bg.write_text(g)
record("signing snippet applied", "signingConfigs" in g and "isShrinkResources = true" in g)
r = run_block("release block 2 (build and check)", R[1], env=env1)
record("signed AAB + APK, apksigner shows the certificate", (app / "app/build/outputs/bundle/release/app-release.aab").exists() and "Signer #1 certificate DN: CN=My Name" in r.stdout, r.stdout)
size = (app / "app/build/outputs/apk/release/app-release.apk").stat().st_size / 1e6
record(f"release APK small with R8 ({size:.1f} MB)", size < 3)
envk = dict(env1, SIGNING_STORE_FILE=str(out / "keys/myapp-upload.jks"), SIGNING_KEY_ALIAS="upload", SIGNING_STORE_PASSWORD=PW, SIGNING_KEY_PASSWORD=PW)
r = run_block("release block 3 (bundletool)", "cd myapp\n" + R[2], env=envk)
inst = sh("adb -s emulator-5556 shell pm list packages com.example.myapp").stdout
record("bundletool installed the bundle", "com.example.myapp" in inst, inst)

print("== references/troubleshooting.md: trigger the errors", flush=True)
inc = sh(f"adb -s emulator-5556 install -r {apk}", check=False)
record("UPDATE_INCOMPATIBLE (debug over release)", "INSTALL_FAILED_UPDATE_INCOMPATIBLE" in inc.stdout + inc.stderr and "signatures do not match" in inc.stdout + inc.stderr, inc.stdout + inc.stderr)
sh("adb -s emulator-5556 uninstall com.example.myapp", check=False)
err = out / "err"
sh(f"cp -r {app} {err}")


def gradle_err(name, task, edit, expect, env=None):
    files = {}
    for path, a, b in edit:
        p = err / path
        files.setdefault(p, p.read_text())
        cur = p.read_text()
        assert a in cur, (path, a)
        p.write_text(cur.replace(a, b, 1))
    r = sh(f"./gradlew -q {task}", cwd=err, check=False, env=env or ENV)
    msg = r.stdout + r.stderr
    record(f"{name}: {expect[:60]}", r.returncode != 0 and expect in msg, msg[-600:])
    for p, t in files.items():
        p.write_text(t)


noh = {k: v for k, v in ENV.items() if k != "ANDROID_HOME"}
lp = (err / "local.properties").read_text()
(err / "local.properties").unlink()
gradle_err("SDK location", "assembleDebug", [], "SDK location not found", env=noh)
(err / "local.properties").write_text(lp)
# an SDK view without platforms (symlinks), so AGP 9.0.1 has to fetch android-37.0 itself
fake = out / "sdk-without-platforms"
fake.mkdir()
for e in SDK.iterdir():
    if e.name not in ("platforms", ".knownPackages", ".temp"):
        (fake / e.name).symlink_to(e)
(fake / "platforms").mkdir()
lp_fake = f"sdk.dir={fake}\n"
(err / "local.properties").write_text(lp_fake)
gradle_err("AGP too old to fetch the platform", "assembleDebug --no-build-cache", [("gradle/libs.versions.toml", 'androidGradlePlugin = "9.5.3"', 'androidGradlePlugin = "9.0.1"')], "Failed to find target with hash string 'android-37'", env=dict(ENV, ANDROID_HOME=str(fake)))
(err / "local.properties").write_text(lp)
sh("./gradlew --stop", cwd=err, check=False)
gradle_err("Gradle too old for AGP", "assembleDebug", [("gradle/wrapper/gradle-wrapper.properties", "gradle-9.6.0-bin.zip", "gradle-9.1.0-bin.zip"), ("gradle/wrapper/gradle-wrapper.properties", "bbaeb2fef8710818cf0e261201dab964c572f92b942812df0c3620d62a529a01", "a17ddd85a26b6a7f5ddb71ff8b05fc5104c0202c6e64782429790c933686c806")], "Minimum supported Gradle version is 9.6.0. Current version is 9.1.0.")
gradle_err("kotlin-android plugin", "assembleDebug", [("app/build.gradle.kts", "plugins {\n", 'plugins {\n  id("org.jetbrains.kotlin.android")\n')], "The 'org.jetbrains.kotlin.android' plugin is no longer required for Kotlin support since AGP 9.0.")
gradle_err("namespace missing", "assembleDebug", [("app/build.gradle.kts", '  namespace = "com.example.myapp"\n', "")], "Namespace not specified")
gradle_err("minSdk too low", "assembleDebug", [("app/build.gradle.kts", "minSdk = 24", "minSdk = 19")], "uses-sdk:minSdkVersion 19 cannot be smaller than version")
pr = err / "app/proguard-rules.pro"
pr.unlink()
gradle_err("ProGuard file missing", "assembleRelease", [], "Supplied proguard configuration does not exist", env=envk)
pr.write_text("")
# version downgrade and -d
for code in ("3", "2"):
    (err / "app/build.gradle.kts").write_text(re.sub(r"versionCode = \d+", f"versionCode = {code}", (err / "app/build.gradle.kts").read_text()))
    sh("./gradlew -q assembleDebug", cwd=err)
    if code == "3":
        sh(f"adb -s emulator-5556 install -r {err}/app/build/outputs/apk/debug/app-debug.apk")
down = sh(f"adb -s emulator-5556 install -r {err}/app/build/outputs/apk/debug/app-debug.apk", check=False)
record("VERSION_DOWNGRADE", "INSTALL_FAILED_VERSION_DOWNGRADE" in down.stdout + down.stderr, down.stdout + down.stderr)
d = sh(f"adb -s emulator-5556 install -r -d {err}/app/build/outputs/apk/debug/app-debug.apk", check=False)
record("(claim) -d installs the lower versionCode of a debuggable app", "Success" in d.stdout, d.stdout + d.stderr)
# unsigned release
(err / "app/build.gradle.kts").write_text((err / "app/build.gradle.kts").read_text().replace('      signingConfig = signingConfigs.getByName("release")\n', ""))
sh("./gradlew -q assembleRelease", cwd=err, env=envk)
uns = next((err / "app/build/outputs/apk/release").glob("*unsigned*.apk"), None)
nc = sh(f"adb -s emulator-5556 install {uns}", check=False) if uns else None
record("NO_CERTIFICATES for an unsigned APK", nc is not None and "INSTALL_PARSE_FAILED_NO_CERTIFICATES" in nc.stdout + nc.stderr, (nc.stdout + nc.stderr) if nc else "no unsigned apk")

sh("for s in $(adb devices | awk '/^emulator-/{print $1}'); do adb -s $s emu kill; done", check=False)
print(f"checks: {sum(results)} ok, {len(results) - sum(results)} failed   (outputs: {out})")
sys.exit(0 if all(results) else 1)
