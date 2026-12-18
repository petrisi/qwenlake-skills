# C# with Godot 4 (.NET build)

Use C# when the project already is C#, when a .NET library is needed (NuGet), for
CPU-heavy code (procedural generation, pathfinding, simulation), or when the team prefers
it. Everything in the engine API is available from both languages. Limits of C#:
- needs the **.NET build** of Godot (`_mono_` downloads) and the **.NET 10 SDK** (4.8);
- **no web export** for C# projects in 4.8 (desktop works; Android is supported but experimental; iOS needs a Mac);
- larger exports (the .NET runtime ships in a `data_<Assembly>_<platform>` folder);
- the editor does not create the project files from the command line: write them by hand.

GDScript files still work in a C# project (mixed projects are fine).

## Project files (tested, no editor needed)

```
mygame/
  project.godot     # features include "C#", [dotnet] assembly name
  MyGame.csproj     # name = assembly name
  MyGame.sln        # needed for export; classic .sln format
  Main.cs, Main.tscn, Player.cs ...
```
```ini
; project.godot
[application]
config/features=PackedStringArray("4.8", "C#")

[dotnet]
project/assembly_name="MyGame"
```
```xml
<!-- MyGame.csproj -->
<Project Sdk="Godot.NET.Sdk/4.8.0">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <EnableDynamicLoading>true</EnableDynamicLoading>
    <Nullable>enable</Nullable>
  </PropertyGroup>
</Project>
```
```sh
dotnet new sln -n MyGame --format sln     # .NET 10 makes .slnx by default; export looks for .sln
dotnet sln MyGame.sln add MyGame.csproj
dotnet build                                # restores Godot.NET.Sdk from nuget.org
```
`Godot.NET.Sdk/<version>` must equal the Godot version. Build output goes to
`.godot/mono/temp/bin/Debug/`; Godot loads it when the game starts.

## The C# verify loop

```sh
dotnet build                                          # compile errors with file(line,col)
GD --headless --path . --import
GD --headless --path . --quit-after 120               # runtime errors in the log
GD --path . --fixed-fps 60 -s $S/playtest.gd -- --scene res://Main.tscn --steps steps.json
```
`GD` = the .NET build's binary (`..._mono_win64_console.exe`, `..._mono_linux.x86_64`).
Rebuild after every C# change: the command line does not build automatically, and a stale
DLL runs old code. `playtest.gd` (GDScript) drives C# scenes too and reads `[Export]` and
public members by their C# names (`Player:Speed`).

## Script rules

- `public partial class Player : CharacterBody2D` — `partial` is required (source generators).
- Class name = file name (`Player.cs`), case-sensitive; otherwise "Cannot instantiate C#
  script because the associated class could not be found". Namespaces are allowed.
- Attach in `.tscn` like any script: `[ext_resource type="Script" path="res://Player.cs" id="1"]`.

## API mapping (GDScript → C#)

| GDScript | C# |
|---|---|
| `func _physics_process(delta)` | `public override void _PhysicsProcess(double delta)` (delta is `double`) |
| `velocity.x = 5` | `Velocity` is a struct property: `var v = Velocity; v.X = 5; Velocity = v;` |
| `$Sprite`, `%Score` | `GetNode<Sprite2D>("Sprite")`, `GetNode<Label>("%Score")` |
| `@onready var s = $S` | assign in `_Ready()` |
| `@export var speed := 2.0` | `[Export] public float Speed { get; set; } = 2f;` |
| `@export_range(0, 10)` | `[Export(PropertyHint.Range, "0,10")]` |
| `signal hit(dmg)` | `[Signal] public delegate void HitEventHandler(int dmg);` |
| `hit.emit(3)` | `EmitSignal(SignalName.Hit, 3);` |
| `hit.connect(f)` | `Hit += f;` (or `Connect(SignalName.Hit, Callable.From<int>(f))`) |
| `await get_tree().create_timer(1).timeout` | `await ToSignal(GetTree().CreateTimer(1), SceneTreeTimer.SignalName.Timeout);` |
| `await tween.finished` | `await ToSignal(tween, Tween.SignalName.Finished);` |
| `preload/load("res://x.tscn")` | `GD.Load<PackedScene>("res://x.tscn")` |
| `scene.instantiate()` | `scene.Instantiate<Enemy>()` |
| `Input.is_action_pressed("jump")` | `Input.IsActionPressed("jump")` |
| `print()`, `push_error()` | `GD.Print()`, `GD.PushError()` |
| `Array`, `Dictionary` (to Godot) | `Godot.Collections.Array<T>`, `Godot.Collections.Dictionary<K,V>` |
| `class_name Item extends Resource` | `[GlobalClass] public partial class Item : Resource` |
| `@tool` | `[Tool]` on the class |
| `is_instance_valid(n)` | `GodotObject.IsInstanceValid(n)` |

Engine names are PascalCase (`MoveAndSlide`, `IsOnFloor`, `GlobalPosition`). Generated
constants avoid strings: `SignalName.X`, `PropertyName.X`, `MethodName.X`.
Use `System.Collections.Generic` for internal data; Godot collections only where the
engine needs them (exports, signals, `Call`).

## Example

```csharp
using Godot;

public partial class Player : CharacterBody2D
{
    [Signal] public delegate void JumpedEventHandler();
    [Export] public float Speed { get; set; } = 220f;
    [Export] public float JumpVelocity { get; set; } = -420f;
    private readonly float _gravity = ProjectSettings.GetSetting("physics/2d/default_gravity").AsSingle();

    public override void _PhysicsProcess(double delta)
    {
        Vector2 v = Velocity;
        if (!IsOnFloor()) v.Y += _gravity * (float)delta;
        if (Input.IsActionJustPressed("jump") && IsOnFloor())
        {
            v.Y = JumpVelocity;
            EmitSignal(SignalName.Jumped);
        }
        v.X = Input.GetAxis("move_left", "move_right") * Speed;
        Velocity = v;
        MoveAndSlide();
    }
}
```
Custom resource (saved as `.tres` with `script_class="ItemData"`, see `project-files.md`;
in the `.tres` the property names are the C# names):
```csharp
[GlobalClass]
public partial class ItemData : Resource
{
    [Export] public string ItemName { get; set; } = "";
    [Export] public int Damage { get; set; } = 1;
}
```

## Mixing with GDScript

- GDScript → C#: `node.Speed`, `node.TakeDamage(3)` work on exported/public members (C# names).
- C# → GDScript: `node.Get("score")`, `node.Set("score", 3)`, `node.Call("double_it", 21)`,
  `node.Connect("died", Callable.From(OnDied))`. Results are `Variant`: `.AsInt32()`, `.As<T>()`.
- Keep one language per subsystem; cross-language calls lose type checks.

## Performance and memory

- Godot objects are freed by Godot (`QueueFree()`), not by the GC; do not `Dispose()` nodes.
- Avoid allocations in `_Process`/`_PhysicsProcess` (LINQ, `new` lists, string building).
- Cache `GetNode` results in `_Ready`. Calls into the engine cost more than plain C# code:
  batch work in C# and call the engine less often.

## Tests and export

- Tests: gdUnit4Net with `dotnet test` (`references/testing.md`), or plain xUnit/NUnit for
  classes that do not use Godot types.
- Export: install the **.NET** export templates (`4.8.stable.mono` folder), keep the `.sln`,
  then `GD --headless --path . --export-release "Linux" build/game.x86_64`. Ship the binary
  with its `data_<Assembly>_<platform>` folder. A missing `.sln` gives "no solution file
  exists" and a binary that crashes on start.

## Common errors

| Message | Fix |
|---|---|
| `Could not resolve SDK "Godot.NET.Sdk"` | NuGet source missing: `dotnet nuget add source https://api.nuget.org/v3/index.json -n nuget.org`; SDK version must exist |
| `Cannot instantiate C# script ... class could not be found` | `dotnet build` not run, build failed, class name ≠ file name, class not `partial` |
| `The type or namespace name 'Godot' could not be found` | wrong `Sdk=` line in the `.csproj` |
| `CS0260 Missing partial modifier` | add `partial` |
| `CS1612 Cannot modify the return value ... because it is not a variable` | struct property (`Position.X = 1`): copy, change, assign back |
| `no solution file exists` on export | create the `.sln` (classic format) next to the `.csproj` |
| Changes have no effect | rebuild; check that the DLL in `.godot/mono/temp/bin/Debug/` is new |
