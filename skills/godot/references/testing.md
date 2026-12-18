# Testing Godot projects

| Level | Tool | Runs headless |
|---|---|---|
| every script compiles | `scripts/check.gd` | yes |
| game runs without errors | `--headless --quit-after N` + read the log | yes |
| behaviour by input (movement, menus, rules) | `scripts/playtest.gd` steps | yes (shots need a display) |
| unit/scene tests, GDScript | GUT 9.x | yes |
| unit/scene tests, C# | gdUnit4Net (`dotnet test`) | yes |
| how it looks | `playtest.gd` `shot` + looking at the PNG | needs a display / `xvfb-run` |

## playtest.gd

Documented in `SKILL.md` §5. Tips:
- Run with `--fixed-fps 60`: frame numbers and physics are deterministic, the same headless
  and rendered, on Linux and Windows.
- Give the scene time to settle (falling to the floor, `_ready` work) before the first
  `expect`: 20-40 frames.
- `press`/`release` send `InputEventAction`s: polling (`is_action_pressed`, `get_axis`) and
  event handlers both see them. A press lasting N frames moves N/60 s worth.
- `is_action_just_pressed` needs the press and the check in different frames: release at
  least 2 frames later.
- UI: `click` a Control path; keyboard navigation with `press: "ui_down"` / `"ui_accept"`.
- Keep steps files in `test/` and run them in CI; one file per scenario.

## GUT (GDScript)

Install GUT 9.x (Godot 4) into `addons/gut/` (release zip or `git clone --depth 1 -b v9.6.1
https://github.com/bitwes/Gut` and copy `addons/gut`). The command line runner works without
enabling the plugin.
```gdscript
# test/test_player.gd
extends GutTest

func test_falls_under_gravity() -> void:
	var p: CharacterBody2D = preload("res://player.tscn").instantiate()
	add_child_autofree(p)
	await wait_physics_frames(10)
	assert_gt(p.position.y, 0.0)

func test_score_starts_at_zero() -> void:
	assert_eq(Game.score, 0)        # autoloads exist in GUT runs
```
```sh
G --headless --path . --import
G --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://test -gexit -gjunit_xml_file=build/gut.xml
```
Exit code 0 = all passed; the JUnit XML has `failures="N"`. Useful: `assert_eq/ne/gt/lt/true/null`,
`assert_signal_emitted` (after `watch_signals(obj)`), `double()`/`stub()` for mocks,
`wait_seconds`, `wait_frames`, `parameters` for table tests. Files must start with `test_`
and extend `GutTest`.

## gdUnit4Net (C#), tested with Godot 4.8

Add to the game's `.csproj` (one project; tests in a `test/` folder):
```xml
<ItemGroup>
  <PackageReference Include="Microsoft.NET.Test.Sdk" Version="18.13.0" />
  <PackageReference Include="gdUnit4.api" Version="5.1.0-rc7" />
  <PackageReference Include="gdUnit4.test.adapter" Version="3.2.0" />
</ItemGroup>
```
`gdUnit4.test.adapter` 3.2.0 requires `gdUnit4.api` ≥ 5.1.0-rc6 (stable 5.0.0 fails restore
with NU1605). Check newer versions on nuget.org. `.runsettings` (path to the .NET build):
```xml
<RunSettings>
  <RunConfiguration><EnvironmentVariables><GODOT_BIN>/abs/path/Godot_v4.8-stable_mono_linux.x86_64</GODOT_BIN></EnvironmentVariables></RunConfiguration>
  <GdUnit4><Parameters>--headless</Parameters></GdUnit4>
</RunSettings>
```
```csharp
namespace MyGame.Tests;
using System.Threading.Tasks;
using GdUnit4;
using static GdUnit4.Assertions;

[TestSuite]
public class PlayerTest
{
    [TestCase, RequireGodotRuntime]
    public void DefaultSpeed()
    {
        var p = new Player();
        AssertThat(p.Speed).IsEqual(220f);
        p.Free();
    }

    [TestCase, RequireGodotRuntime]
    public async Task LandsOnFloor()
    {
        var runner = ISceneRunner.Load("res://Main.tscn");
        await runner.SimulateFrames(90);
        var player = runner.FindChild("Player") as Player;
        AssertThat(player!.Position.Y).IsGreater(470f);
    }
}
```
```sh
dotnet test --settings .runsettings
```
- Any test that creates or touches Godot objects needs `[RequireGodotRuntime]`; without it
  the test host crashes ("Test host process crashed").
- `ISceneRunner`: `SimulateFrames`, `SimulateActionPressed`, `SimulateKeyPressed`,
  `SimulateMouseButtonPressed`, `SetMousePosition`, `AwaitSignal`, `AwaitMillis`, `FindChild`,
  `GetProperty`, `Invoke`.
- Plain C# logic without Godot types can also use xUnit/NUnit in a separate test project.

## What to test

- Rules and data (damage, inventory, scoring, save/load round trips) as unit tests.
- Movement and collisions as scene tests or play-test steps with position checks.
- Every screen once as a screenshot after changes to scenes, themes or cameras.
- Exported build starts: `build/game --headless --quit-after 120` exit 0, no `ERROR`.
