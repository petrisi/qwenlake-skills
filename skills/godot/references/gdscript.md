# GDScript (Godot 4)

Indentation-based (tabs by convention), Python-like, statically typed when annotated. Use
types everywhere: errors show at parse time and typed code runs faster.

## Script skeleton

```gdscript
class_name Player                     # optional: global type name (needs --import to register)
extends CharacterBody2D

signal died
signal health_changed(value: int)

const SPEED := 200.0
@export var max_health: int = 3                   # shown in the inspector, set in .tscn
@export_range(0.0, 1.0) var friction := 0.2
@export var weapon_scene: PackedScene
@onready var sprite: Sprite2D = $Sprite           # resolved when the node enters the tree
@onready var hud: Label = %HealthLabel            # unique name (unique_name_in_owner)

var health: int:
	set(v):
		health = clampi(v, 0, max_health)
		health_changed.emit(health)

func _ready() -> void:
	health = max_health

func _physics_process(delta: float) -> void:      # physics, movement: fixed rate
	pass

func _process(delta: float) -> void:              # visuals, per rendered frame
	pass

func _unhandled_input(event: InputEvent) -> void: # input not consumed by UI
	if event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
```

Order of callbacks: `_init` → `_enter_tree` → children `_ready` → own `_ready` (children
first). `@onready` vars are set just before `_ready`.

## Everyday API

| Need | Code |
|---|---|
| child node | `$Sprite`, `$"Path/With Spaces"`, `get_node("A/B")`, `%Unique` |
| optional node | `get_node_or_null("A")` |
| instance a scene | `var e := enemy_scene.instantiate() as Enemy; add_child(e)` |
| load at parse time / run time | `preload("res://x.tscn")` / `load(path)` |
| remove a node | `queue_free()` (end of frame); never `free()` a node in use |
| timer | `await get_tree().create_timer(1.5).timeout` or a `Timer` node |
| tween | `create_tween().tween_property(self, "modulate:a", 0.0, 0.5)` |
| connect | `button.pressed.connect(_on_pressed)`; with args `s.connect(f.bind(x))` |
| emit | `died.emit()`; `health_changed.emit(3)` |
| wait for a signal | `await anim.animation_finished` |
| groups | `add_to_group("enemies")`; `get_tree().get_nodes_in_group("enemies")`; `get_tree().call_group("enemies", "stun")` |
| deferred | `call_deferred("add_child", n)` or `add_child.call_deferred(n)` (inside physics callbacks) |
| random | `randf()`, `randi_range(1, 6)`, `RandomNumberGenerator` with `seed` for repeatable runs |
| print | `print()`, `prints()`, `printerr()`, `push_warning()`, `push_error()` |

## Types and collections

`int`, `float`, `bool`, `String`, `StringName` (`&"x"`), `Vector2/3`, `Color`, `Array`,
`Array[Enemy]` (typed), `Dictionary`, `Dictionary[String, int]` (typed, 4.4+),
`PackedVector2Array`, `Callable`, `Variant`. Casts: `x as Node2D` (null if wrong),
`int(s)`, `str(x)`, `float(s)`. `is` checks type. Integer division warns: write `7 / 2.0`.

Enums and match:
```gdscript
enum State { IDLE, RUN, JUMP }
var state := State.IDLE
match state:
	State.IDLE: pass
	State.RUN, State.JUMP: pass
	_: pass
```
Lambdas: `func(x): return x * 2`; `array.filter(func(e): return e.alive)`; `sort_custom`.

## Autoloads (singletons)

A script or scene listed in `[autoload]` is added under `/root` before the main scene and
is reachable everywhere by its name (`Game.score += 1`). Use for global state, scene
switching, settings, audio. Keep them small; no references to nodes of a specific level.

## Resources as data

```gdscript
class_name ItemData extends Resource
@export var name: String
@export var icon: Texture2D
@export var damage := 1
```
Save as `.tres`, load with `load("res://items/sword.tres") as ItemData`. Loaded resources
are shared: `duplicate()` before changing one per instance. `@export var item: ItemData`
lets a scene reference one.

## Common errors

| Message | Cause |
|---|---|
| `Invalid access to property or key 'x' on a base object of type 'null instance'` | node path wrong or node freed; check `$Path`, `%Name`, use `is_instance_valid()` |
| `Identifier "X" not declared in the current scope` | typo, missing `class_name` registration (run `--import`), or Godot 3 API |
| `Cannot call method 'x' on a null value` | `@onready` used before `_ready`, or `get_node` failed |
| `Invalid call. Nonexistent function 'x' in base 'Y'` | wrong class (check `extends`), renamed Godot 3 function |
| `Can't change this state while flushing queries` | add/remove physics objects inside a physics signal: use `call_deferred` |
| `The function signature doesn't match the parent` | override with the exact parameters and types of the engine method |
| `Cyclic reference` / preload loops | two scripts `preload` each other: use `load()` or `class_name` types |

## Style

`snake_case` functions and variables, `PascalCase` classes and nodes, `SCREAMING_CASE`
constants, signals in past tense (`died`, `item_picked`), private members with `_`. One
class per file; file name = `snake_case` of the class. Format with `gdscript-formatter`
(GDQuest) if installed.
