# Coding Standards — GDScript

**Status:** Active
**Last updated:** 2026-11-14

## Philosophy

Code is read far more often than it is written. Optimise for the next person — who may be you in
six months, or an AI agent with no memory of today. Small files, explicit dependencies, typed
public APIs, and comments that explain intent.

## Formatting

- **Tabs** for indentation, one level per block. (Godot's default.)
- Max line length: **100 characters**.
- One statement per line.
- Two blank lines between top-level functions; one blank line between logical blocks.
- No trailing whitespace. Files end with a newline.
- Use `snake_case` for files, functions, variables, and signals.
- Use `PascalCase` for classes (`class_name`) and node names.
- Use `UPPER_SNAKE_CASE` for constants.

## Typing

- Type all function parameters and return values.
- Type member variables where the type is stable.
- Prefer `:=` inference for locals when the type is obvious, explicit types when it clarifies.
- Avoid `Variant` in public APIs.

```gdscript
# Good
func enter_car(car: CharacterBody3D) -> void:
	var seat_position := car.global_position + Vector3.UP

# Avoid
func enter_car(car):
	var seat_position = car.global_position + Vector3.UP
```

## Node access

- Cache nodes with `@onready var` and `$Path` when the path is short and stable.
- Use `@export` for inspector wiring in production scenes.
- Never use deep relative paths (`../../..`). If a dependency is far away, it is a design smell.
- Check `is_instance_valid()` before using a node held across frames.

```gdscript
@onready var camera_rig: Node3D = $CameraRig
@onready var visual: Node3D = $Visual
```

## Constants and tuning

- Magic numbers are forbidden in gameplay logic.
- Use named `const` for values that never change at runtime.
- Use `@export` for values designers should tune.
- Group related exports with `@export_group`.

```gdscript
const WALK_SPEED := 6.0
const SPRINT_SPEED := 10.0
@export var mouse_sensitivity := 0.0025
```

## Functions

- One responsibility per function.
- Aim for < 40 lines; split when it grows.
- Prefer early returns over nested conditionals.
- Boolean names read as questions: `is_driving`, `has_package`, `can_enter`.
- Avoid boolean parameters when a named method is clearer: `set_visible(true)` is fine;
  `spawn(true, false)` is not.

## Signals and coupling

- Signals for broadcast; direct calls for owned children.
- Name signals in past tense: `money_changed`, `mission_completed`.
- Connect in `_ready`, not `_init`.
- Disconnect long-lived connections when the receiver may outlive the emitter.
- Never emit a signal every frame if a direct call or polling is cheaper.

## State

- Keep state close to the system that owns it.
- `GameState` owns money; the HUD only displays it.
- Avoid global mutable state beyond deliberate autoloads.
- Save/load methods are explicit: `get_save_data() -> Dictionary`, `load_save_data(data)`.

## Error handling

- Validate external input (save files, config, file paths).
- Use `push_warning` for recoverable problems and `push_error` for programming mistakes.
- Never silently ignore a failed `FileAccess.open`; log and surface it.
- Do not use `assert` for player-facing validation; assertions are for developer invariants.

## Comments and documentation

- Every script starts with a one-line purpose comment.
- Every public function has a short doc comment if its name is not self-explanatory.
- Comment *why*, not *what*.
- Keep `TODO` comments actionable and reference an issue: `# TODO(#42): ...`.
- Do not leave commented-out code. Git remembers it.

```gdscript
## Places the player beside the car and restores collision.
func exit_car() -> void:
```

## Performance

- Avoid `get_node()` in `_process`/`_physics_process`.
- Avoid allocating arrays/dictionaries every frame in hot paths.
- Reuse vectors and transforms where practical.
- Use groups sparingly; cache results when iterating often.
- Profile before optimising. Record the measurement in the PR.

## File organisation

- One script per file; file name matches the class.
- Scenes mirror script paths.
- Domain folders, not type folders inside domains.
- Prefer composition (child nodes/scripts) over inheritance.
- A base class is justified only when at least three siblings share behaviour.

## Review checklist

- [ ] Public APIs typed.
- [ ] No magic numbers in gameplay.
- [ ] No deep node paths.
- [ ] No per-frame allocations or lookups.
- [ ] Signals connected once.
- [ ] Save/load handled if state changed.
- [ ] Docs and changelog updated.
- [ ] Tested in editor, not just parsed by CI.
