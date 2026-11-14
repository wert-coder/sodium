# ADR-0001 — Use Godot 4

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [TDD](../03-technical/tdd.md)

## Context

We need a game engine for a single-player 3D open-world game. The team is one developer plus AI
assistance, with no prior engine investment and no budget for licenses. The game must be
distributable without royalties and buildable on macOS. Iteration speed matters more than
maximum graphical fidelity, because the project's risk is scope, not rendering.

Candidates: Godot 4, Unity 6, Unreal Engine 5, Three.js/WebGL.

## Decision

Use **Godot 4.7.2 (standard, GDScript)** for the project.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Godot 4 | MIT license, ~100 MB, instant iteration, good 3D, desktop export, large docs | Smaller asset ecosystem; fewer AAA examples | **Chosen** |
| Unity 6 | Huge ecosystem, C#, mature 3D | Licensing/account friction, multi-GB install, compile times, runtime fee history | Rejected for now |
| Unreal 5 | Best open-world rendering, World Partition | Very heavy, C++/Blueprints, long builds, overkill for our art scale | Rejected |
| Three.js | Zero install, web-native | No built-in open-world tooling, custom engine work, weak large-world performance | Rejected |

## Consequences

### Positive

- No license cost and no revenue share.
- Fast edit-run loop, ideal for a solo/AI workflow.
- Small repository and build artifacts.
- Full source access if we need engine changes.

### Negative / accepted costs

- We must build open-world tooling (streaming, traffic) ourselves.
- Fewer ready-made realistic asset packs than Unreal/Unity.
- Console export later requires third-party work.

### Follow-ups

- Prototype the dense-city frame budget early (done in the slice).
- Evaluate C# or GDExtension only if GDScript becomes the measured bottleneck.
- Revisit only if shipping on consoles becomes mandatory.

## Review date

End of the core sandbox phase, after profiling the first real district.
