# Testing Android apps

| Kind | Where | Task | Speed |
|---|---|---|---|
| Unit tests (`src/test`) | JVM on the computer | `./gradlew testDebugUnitTest` | seconds |
| Instrumented / UI tests (`src/androidTest`) | device or emulator | `./gradlew connectedDebugAndroidTest` | minutes (builds and installs a test APK) |

## Run

```sh
cd myapp
./gradlew -q testDebugUnitTest
ls app/build/test-results/testDebugUnitTest/
./gradlew -q connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=com.example.myapp.ui.main.CounterTest
ls app/build/outputs/androidTest-results/connected/debug/
```

- Results: JUnit XML in `app/build/test-results/` (unit) and
  `app/build/outputs/androidTest-results/connected/debug/` (instrumented); HTML reports under
  `app/build/reports/`. On failure Gradle prints only "There were failing tests": read the XML.
- `connectedDebugAndroidTest` runs on **every** connected device (set `ANDROID_SERIAL` for one)
  and **uninstalls the app** afterwards.
- One class or method: `-Pandroid.testInstrumentationRunnerArguments.class=pkg.Class` (or
  `pkg.Class#method`). Unit tests: `--tests 'pkg.Class'`.
- Turn off animations on the test device (SKILL.md section 4) to avoid flaky UI tests.

## Compose UI tests

Give elements a stable handle with `Modifier.testTag("…")` (or find them by text / content
description), act, then assert on the new state. Example for a button that counts clicks:

```kotlin
// app/src/main/.../MainScreen.kt
var count by rememberSaveable { mutableIntStateOf(0) }
Button(onClick = { count++ }, modifier = Modifier.testTag("ok")) { Text("OK") }
Text("Clicked $count times", modifier = Modifier.testTag("count"))

// app/src/androidTest/.../CounterTest.kt
class CounterTest {
  @get:Rule val rule = createAndroidComposeRule<MainActivity>()
  @Test fun okCountsClicks() {
    rule.onNodeWithTag("count").assertTextEquals("Clicked 0 times")
    rule.onNodeWithTag("ok").performClick()
    rule.onNodeWithTag("ok").performClick()
    rule.onNodeWithTag("count").assertTextEquals("Clicked 2 times")
  }
}
```

- `createAndroidComposeRule<MainActivity>()` launches the real activity; `createComposeRule()` +
  `setContent { … }` tests a single composable.
- Waiting: Compose tests wait for the UI to be idle automatically; for async data use
  `rule.waitUntil(5_000) { rule.onAllNodesWithTag("row").fetchSemanticsNodes().isNotEmpty() }`,
  never `Thread.sleep`.
- Debug a failing finder: `rule.onRoot().printToLog("TREE")` and read `adb logcat -s TREE`.
- Views (XML layouts): Espresso, `onView(withId(R.id.ok)).perform(click())`; system dialogs and
  other apps: UI Automator (`androidx.test.uiautomator`).
- Outside a test, from a script: `android layout` / `android input` (SKILL.md section 5).
