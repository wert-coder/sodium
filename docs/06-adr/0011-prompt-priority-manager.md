# ADR-0011 — Priority-managed HUD prompts and objectives

- **Status:** Accepted
- **Date:** 2026-12-21
- **Deciders:** Project lead
- **Related:** [UI/UX](../02-game-design/ui-ux.md), [TDD](../03-technical/tdd.md), [Architecture](../03-technical/architecture.md), [Test plan](../07-qa-release/test-plan.md), [ADR-0010](0010-guided-start-onboarding.md)

## Context

The HUD arbitrated two text channels — the bottom-centre interaction prompt and the top-right
objective card — with a base string and a dictionary of source-keyed overrides. Overrides were
resolved by reverse dictionary insertion order, so "newest source registered" won regardless of
what the prompt meant. Street furniture, shops, side-job boards, and vehicle hints all competed
on the same implicit tier. In practice, a walk-up shop or an active side job could hide the
mission's failure text and its retry prompt, leaving the player without recovery instructions.
The outcome also depended on which node refreshed its claim last, and stale claims from freed
objects were only cleaned when a channel was read.

This step also sits immediately before the HUD split (step 4). Extracting arbitration first
keeps prompt precedence testable as a pure unit instead of spreading it through layout code.

## Decision

1. **One pure `PromptManager` owns one text channel.** `game/scripts/ui/prompt_manager.gd`
   (`RefCounted`) keeps a base line and source-keyed claims carrying text, priority, and
   registration order. `HUD` owns one manager for the prompt and one for the objective and keeps
   its existing public methods (`set_prompt`, `set_prompt_override`, `has_prompt_override`,
   `set_objective`, `set_objective_override`, plus `has_objective_override`). The override methods
   take an optional priority argument.
2. **Three explicit tiers.** `PRIORITY_CONTEXT` (10) covers street furniture and vehicle
   enter/exit hints. `PRIORITY_ACTIVITY` (20, the default) covers shops, boards, and side jobs,
   preserving existing call sites. `PRIORITY_CRITICAL` (30) is reserved for mission failure and
   the retry prompt. The mission's own step prompt and objective stay the base fallback.
3. **Ties keep the existing behavior.** Equal priorities still prefer the most recently
   registered source, and a source updating its own text keeps its registration place. Clearing
   removes only that source's claim. Claims whose owner has been freed are pruned before every
   read, so a deleted node cannot pin stale text.
4. **Failure is a critical pair.** `MissionManager` raises both the failure objective and the
   retry prompt to `PRIORITY_CRITICAL`, and releases both on retry, completion, mission start,
   and save load. `StreetInteractor` registers its prompts at `PRIORITY_CONTEXT`; services, job
   boards, and side jobs keep the activity default.
5. **Glyph rendering stays in the HUD.** Managers store raw strings with `{action}` tokens; the
   HUD formats the winning claim through `InputGlyphs.format()` on every change and on
   `device_changed`, so switching devices re-renders whichever claim is currently visible.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Keep dictionaries in `HUD` and add ad hoc checks | Smallest diff | Precedence stays implicit and order-dependent; failure visibility remains fragile | Rejected |
| Pure priority arbiter used by prompt and objective channels (chosen) | Deterministic; pure tests; small HUD API preserved; ready for the HUD split | One new script and an optional argument on override methods | Chosen |
| Priority event bus with queued prompt requests | Decoupled senders | More machinery than the slice needs; lifetime and clearing rules become harder to reason about | Rejected |
| Separate manager classes for prompt and objective | Explicit names | Duplicates identical arbitration logic | Rejected |

## Consequences

### Positive

- Mission failure and retry can no longer be hidden by a nearby shop, board, or active side job;
  retry restores the lower-tier claim automatically.
- Prompt and objective precedence no longer depends on process order between systems, and freed
  sources drop out cleanly.
- Existing HUD call sites and economy precedence tests keep working; new tests exercise the
  manager directly, through the HUD, and in a real game scene.

### Negative / accepted costs

- `HUD` now delegates text arbitration to two small helper objects; step 4 can move these with
  the prompt/objective widgets rather than untangling them later.
- A critical failure claim temporarily hides an active side-job objective and prompt; retrying
  or clearing the failure brings them back. This is intentional because recovery instructions
  are the higher-value message.
- Claims have no expiry timer. Every owner must still clear its own claim when its context ends,
  which existing polling systems already do.

### Follow-ups

- Step 4 (HUD split) should keep `prompt_manager` and `objective_manager` attached to their
  widgets and preserve the public `HUD` methods.
- If a future system needs timed prompts, add an optional TTL to the manager rather than a
  second arbitration path.
- Revisit the tier list only when a new interaction category cannot fit context, activity, or
  critical.

## Review date

Revisit during the HUD split (step 4) and after outside playtests (step 6). If playtests show
that critical failure text hides information players need at the same moment, split the
objective card into a second slot instead of lowering the failure priority.
