# ADR-0012 — HUD composition facade and widget split

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Project lead
- **Related:** [UI/UX](../02-game-design/ui-ux.md), [TDD](../03-technical/tdd.md), [Architecture](../03-technical/architecture.md), [Test plan](../07-qa-release/test-plan.md), [ADR-0011](0011-prompt-priority-manager.md)

## Context

`game/scripts/ui/hud.gd` had grown to 1,491 lines. It built every panel in code, owned the
prompt and objective managers, ran the reticle, hitmarker, target, toast, dialogue, damage,
vehicle-flash, and death timers, and held the public fields that gameplay and the acceptance
suites read directly. Step 3 extracted text arbitration into `PromptManager`; the remaining
file still mixed layout, transient animation, and system wiring, so any HUD change risked
touching unrelated panels and timers.

The HUD surface is heavily used: `prompt_label`, `objective_label`, `toast_label`,
`radio_label`, `story_label`, `vehicle_condition_label`, the manager fields, the death and
dialogue nodes, the crosshair and hitmarker nodes, and a few test hooks (`_apply_text`,
`_toast_tag`, `_hitmarker_lines`, `_notification_color`) are read outside `hud.gd`.

## Decision

1. **`HUD` stays a `CanvasLayer` facade.** `game/scripts/ui/hud.gd` keeps every existing public
   field, method, constant, and the four private test hooks, plus the existing signal wiring.
   Fields remain assignable aliases to the widget nodes, so callers do not need to know the
   split.
2. **Ten focused widgets under `Root`.** Every panel lives in its own `Control` script in
   `game/scripts/ui/`:
   - `hud_damage.gd` — full-screen incoming-fire and crash flash;
   - `hud_status.gd` — wallet, district heat, and story strip;
   - `hud_objective.gd` — objective card and its `PromptManager`;
   - `hud_clock.gd` — clock, weather phase, and camera view readout;
   - `hud_vitals.gd` — body condition, health bar, and health readout;
   - `hud_vehicle.gd` — speed, body-condition strip, and car radio readout;
   - `hud_combat.gd` — target strip, weapon/ammo card, reticle, and hitmarker;
   - `hud_interaction.gd` — interaction prompt, its `PromptManager`, and controls hint;
   - `hud_feed.gd` — dialogue band and toast notifications;
   - `hud_death.gd` — knockout/busted shade.
3. **Managers travel with their text.** `objective_manager` lives on `HudObjective` and
   `prompt_manager` lives on `HudInteraction`; `hud.prompt_manager` and
   `hud.objective_manager` reference the same instances as ADR-0011 requires. The facade's
   `set_prompt*`/`set_objective*` methods still own the update check and call the widget's
   refresh so glyph rendering stays in one place per channel.
4. **Layout and behaviour are unchanged.** Anchors, offsets, styles, timings, signal handlers,
   and label strings are copied verbatim. `_ready` still performs the same initial sync and
   first toast-width fit. Each widget ignores the mouse and adds no processing beyond the timer
   it already owned.
5. **The public contract is the tested contract.** The new `hud_test` suite checks widget
   composition, the alias fields, the legacy hooks, manager ownership, and the status, clock,
   vitals, vehicle, radio, combat, prompt, objective, hint, toast, dialogue, damage, and death
   behaviour through the facade.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Leave `hud.gd` as one file and only extract managers | Smallest diff | Layout, timers, and wiring stay coupled; step 5 accessibility would keep editing the monolith | Rejected |
| Composition facade over focused widgets (chosen) | Panels and timers become independently readable; public API and tests keep working; each widget owns its nodes and managers | One facade plus ten small scripts; fields are assigned at `_ready` | Chosen |
| One scene per widget (`hud_widgets.tscn` or inherited scenes) | Editor-inspectable layout | Adds scene files and breaks the code-built UI convention; harder to review visually in diffs | Rejected |
| Split by screen corner only (left/right/centre) | Fewer files | Combat and status still mix unrelated timers and states | Rejected |

## Consequences

### Positive

- A change to one panel (for example the accessibility pass on text and bars) no longer requires
  reading timers and styles for every other panel.
- Prompt and objective arbitration live beside the labels they drive, while the public
  `HUD` methods and fields remain unchanged for all existing callers.
- `hud_test` adds 181 focused checks and existing suites continue to exercise the facade in the
  live game scene.

### Negative / accepted costs

- `HUD` is still a sizable facade because preserving the public field surface is deliberate;
  new code should call the widget directly, not add more aliases.
- Grouping widgets changes the sibling draw order of non-overlapping panels compared with the
  old flat `Root` list. No panel anchors or offsets changed, and overlapping layers keep their
  relative order (damage flash under the labels, death overlay above everything).
- The facade's legacy private hooks keep `_toast_tag`, `_hitmarker_lines`, `_apply_text`, and
  `_notification_color` alive; tests should prefer widget fields for new assertions.

### Follow-ups

- Step 5 (accessibility) should extend the widgets and `UIStyle` rather than adding another
  overlay layer in `hud.gd`.
- If a panel gains enough state to need its own manager, keep it on that widget and expose it
  through a facade alias only when callers need it.
- Revisit the composition order if a future panel overlaps the crosshair or dialogue band.

## Review date

Revisit during step 5 (accessibility) and after outside playtests (step 6). If the facade
grows new presentation logic, move that logic into the owning widget instead.
