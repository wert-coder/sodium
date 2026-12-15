# Start Here

You do not need to know anything about game development to use this repository. This page
explains what exists, what the words mean, and how to see the game running.

## The 60-second version

Sodium is a game where you walk and drive around a city, take a job, and get paid. The
current version is a **prototype** made of simple coloured boxes. That is intentional: the goal is
to prove the *gameplay* works before spending months on art.

You run it by opening the `game/` folder in **Godot**, a free game engine, and pressing **F5**.
Godot reads `.tscn` files (scenes) and `.gd` files (scripts) and turns them into a playable game.

## How the project is organised

| Folder | What is inside | Who touches it |
| --- | --- | --- |
| `docs/` | The plan, design, technical decisions, and rules | Everyone |
| `game/` | The actual Godot project | Programmers, artists |
| `game/scenes/` | Reusable objects: player, vehicle, main world | Programmers |
| `game/scripts/` | Behaviour written in GDScript | Programmers |
| `game/assets/` | Art, audio, materials | Artists |
| `.github/` | GitHub Actions CI, issue forms, and PR template | Maintainers |
| `tools/` | Helper scripts | Maintainers |

Inside Godot, a **scene** is a tree of **nodes**. A node is a small object with one job: a mesh
node draws a shape, a collision node makes it solid, a camera node defines the view, a script
node runs code. The `Main` scene builds the city, spawns the player, and starts the first
authored contract, First Job.

## Playing the current slice

1. Install Godot **4.7.2** (standard version). If it is already installed on this machine, it is at
   `~/Applications/Godot.app`.
2. Open Godot → **Import** → `Projects/sodium/game/project.godot` → **Import & Edit**.
3. Press **F5**.
4. Click the game window if the mouse is not captured.

| Key / control | What it does |
| --- | --- |
| `W A S D` / left stick | Walk |
| Mouse / right stick | Look around |
| `Shift` / `RT` | Sprint |
| `Space` / `A` | Jump |
| `F` / `Y` | Get in / out of a car |
| `E` / `X` | Interact with the mission marker |
| `P` / pause menu **PHONE** | Open the phone: contracts, jobs, contacts, messages, map shortcut |
| `R` / D-pad Up | Retry from the checkpoint after a mission failure |
| `M` / View | Open the city map; drag to pan, scroll to zoom, `M`/`Esc`/`B` to close |
| `F3` | Show or hide the developer AI overlay (lanes, paths, signals, sidewalks, pedestrians) |
| `F5` / `F9` | Save / load the slot selected in the pause menu |
| `Esc` / Menu | Open the pause menu and release the mouse |

The HUD, mission prompts, pause menu, and map footer swap between keyboard and controller
glyphs as soon as you press a key or move a stick.

Follow the yellow marker. Pick up the package with `E`, then follow the green marker and deliver
it with `E`. You earn $500. Rosa's lines appear as subtitles above the prompt at each beat and fade
on their own. If traffic knocks you out, the mission fails; press `R` to retry from
the last checkpoint. After First Job, press `P` and open `CONTRACTS` to start the next available
contract; later contracts unlock as you finish each one. Step into the cyan ring on the sidewalk
near spawn to autosave; the pause menu shows three manual slots with their mission, cash, playtime,
timestamp, and thumbnail.

Traffic obeys fixed-time lights at every intersection. On each mast the top lamp is the
north-south state and the bottom lamp is the east-west state; cars stop at red and go on green.
Pedestrians walk the sidewalks and cross only at zebra crossings; they route around the player
and nearby cars. Press `F3` to see the lane lines, each car's path, the light state, the sidewalk
graph, and pedestrian routes drawn on the road.

## The words in this repository

These terms appear constantly. You can skip the ones you know.

- **Engine** — software that provides rendering, physics, input, and audio. We use Godot.
- **GDScript** — Godot's Python-like scripting language.
- **Scene (`.tscn`)** — a saved tree of nodes, like a prefab or a level.
- **Node** — the building block of a scene (mesh, camera, light, collision shape, script).
- **Autoload** — a script Godot keeps running globally, such as our `GameState` and `SaveManager`.
- **Greybox** — a playable level made of simple shapes so design can be tested before art.
- **Vertical slice** — a small but complete piece of the game that proves every core system works.
- **GDD** — Game Design Document: what the game is and how it plays.
- **TDD** — Technical Design Document: how the game is built.
- **ADR** — Architecture Decision Record: a short note explaining one important technical choice.
- **Milestone** — a group of work with a clear finish line (e.g. "playable slice").
- **Backlog** — the ordered list of future work.
- **Scope** — the boundary of what is being built now. Scope creep is adding things outside it.
- **Polish** — small improvements that make good systems feel great (timing, feedback, sound).
- **Primitive mesh** — a built-in shape (box, cylinder, sphere). The slice uses these.
- **Draw call** — one instruction to the GPU. Fewer is faster.
- **Frame budget** — the milliseconds available per frame (16.7 ms at 60 FPS).
- **Streaming** — loading and unloading parts of the world as the player moves.
- **LOD** — level of detail: simpler meshes when an object is far away.
- **CI** — continuous integration: a robot that checks every push.
- **Repository / repo** — the versioned project folder tracked by git.
- **Commit** — a saved snapshot of changes with a message.
- **Branch** — a parallel line of work, merged back when ready.
- **Issue** — a tracked task, bug, or idea on GitHub.
- **Pull request (PR)** — a request to merge a branch, with review and checks.
- **Save versioning** — a number in save files so old saves can be upgraded safely.

## What "done" means here

A feature is not done when it compiles. It is done when:

1. It runs in the game.
2. It survives save → quit → load.
3. It is documented (design or technical, whichever applies).
4. It is listed in `CHANGELOG.md`.
5. It passes the smoke checklist in `docs/07-qa-release/test-plan.md`.
6. It is pushed to GitHub with a clear commit.

## Where to go next

- Want to understand the game? Read the [vision](01-vision/vision.md) and [GDD](02-game-design/gdd.md).
- Want to understand the code? Read the [TDD](03-technical/tdd.md) and
  [architecture](03-technical/architecture.md).
- Want to know what happens next? Read the [roadmap](05-production/roadmap.md).
- Want to contribute? Read [CONTRIBUTING.md](../CONTRIBUTING.md).
