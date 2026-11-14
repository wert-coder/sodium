# Risk Register

**Status:** Active
**Last updated:** 2026-11-14
**Review cadence:** weekly, and at every milestone boundary

Scoring: Probability (1–5) × Impact (1–5) = Score. **≥ 15** is a red risk requiring active
mitigation and a decision; **8–14** is amber; **≤ 7** is green and monitored.

## Active risks

| ID | Risk | P | I | Score | Mitigation | Trigger / early warning | Owner |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R1 | Scope explosion — the game grows faster than it can be finished | 5 | 5 | **25** | Hard phase gates; pillar tests; de-scope ladder; no new features during polish | New epics added to the current milestone; "just one more system" | Lead |
| R2 | Solo developer bandwidth and motivation | 4 | 5 | **20** | Small weekly wins; visible builds; AI assistance; documentation reduces rework; schedule rest | Two weeks without a playable commit | Lead |
| R3 | Open-world performance at city scale | 4 | 4 | **16** | Budgets from day one; streaming prototype early; profile each milestone; GDScript escape hatch | Frame time > 20 ms in the slice or district test | Tech |
| R4 | Procedural city feels repetitive and lifeless | 4 | 4 | **16** | Kits + authored POIs in production; district rules; landmark pass; playtest "describe the city" | Playtesters call it "generic" or "empty" | Design/Art |
| R5 | Save corruption or lost progress | 2 | 5 | **10** | Versioned schema, validation, atomic v2, backup, migration tests | Any failed load in testing | Tech |
| R6 | Writing/narrative quality falls short of tone | 3 | 4 | **12** | Small cast, tight missions, external sensitivity reader, mission-first writing | Playtesters skip dialogue or call it edgy | Narrative |
| R7 | Asset licensing problem blocks release | 2 | 5 | **10** | Asset register, license gate in PR, original/CC0 only, legal review before store | Unclear license found in build | Lead |
| R8 | GDScript becomes a CPU bottleneck for crowds/AI | 3 | 3 | **9** | Measure, optimise, isolate, port only hot systems to C#/GDExtension | AI budget exceeded by > 50% | Tech |
| R9 | Vehicle handling is not fun | 3 | 4 | **12** | Prototype early, tune with playtests, arcade-first, per-class specs | Playtesters avoid driving | Design |
| R10 | Mission framework hard-codes content and blocks scale | 3 | 4 | **12** | Data-driven runner in 0.2; keep current manager small; no mission-specific hacks in core | Second mission requires code changes | Tech |
| R11 | Art pipeline and asset cost exceed capacity | 4 | 4 | **16** | Stylised realism, kit-based city, trim sheets, outsource selectively, LOD budgets | An asset takes > 2 days instead of hours | Art |
| R12 | Burnout from documentation overhead | 3 | 3 | **9** | Templates, short docs, review only what changes, automation | Docs stale for two milestones | Lead |
| R13 | Platform/export issues (macOS signing, Windows testing) | 3 | 3 | **9** | Export early in Phase 2; test on real hardware; CI build artifacts | Export fails on a clean machine | Tech |
| R14 | Legal/trademark confusion with GTA-like marketing | 2 | 4 | **8** | Original name, assets, story; clear disclaimer; no "GTA" in store copy; legal review | Press describes it as a clone or uses the GTA name | Lead |
| R15 | AI-generated asset provenance | 3 | 3 | **9** | Avoid generated assets with unclear terms; commission or create; register everything | Asset has no clear training/license terms | Art |

## Red risks (score ≥ 15)

### R1 — Scope explosion

**Why it is red:** open-world games are content-hungry; every system suggests three more. The
project's history must not become a graveyard of half-built features.

**Policy**

1. The current milestone is a contract. New work requires removing something of equal size.
2. Every feature names a pillar and a measurable acceptance test.
3. Phase 5 (polish) has a feature freeze; only bugs and performance.
4. The de-scope ladder in the roadmap is pre-approved.

### R2 — Solo bandwidth

**Policy**

1. One playable build per week, even if small.
2. No phase longer than three weeks without a demo.
3. AI does documentation, scaffolding, and tests; the human makes design calls.
4. Rest is part of the schedule, not a reward.

### R3 — Performance

**Policy**

1. Budgets are acceptance criteria, not aspirations.
2. Measure in an exported build at every milestone.
3. Streaming prototype in 0.2; no district art before it passes.
4. Keep a performance journal with numbers in the PR.

### R4 — City repetition

**Policy**

1. Runtime generation is a slice tool only; production uses authored cells and kits.
2. Every district has a landmark, a colour story, a sound story, and a reason to exist.
3. Playtest question: "Describe the city to a friend." If the answer is generic, fix it.

### R11 — Art cost

**Policy**

1. Kits, trim sheets, modular facades, shared props.
2. No unique hero asset without a milestone reason.
3. Stylised realism: fewer details, stronger lighting.
4. Track hours per asset; re-scope if the pipeline is too slow.

## Closed risks

| ID | Risk | Resolution | Date |
| --- | --- | --- | --- |
| — | Engine licensing cost | Godot is MIT; no cost | 2026-11-14 |
| — | Toolchain unavailable | Godot and gh installed; CI configured | 2026-11-14 |

## Review log

| Date | Change | By |
| --- | --- | --- |
| 2026-11-14 | Initial register created | Lead |
