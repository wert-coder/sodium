# Documentation Index

This folder is the single source of truth for Sodium. Every decision that affects the
game or the codebase belongs here. If a document and the code disagree, the document is wrong
until proven otherwise — fix it in the same change.

## Reading order

| # | Document | What it answers |
| --- | --- | --- |
| 0 | [Start Here](00-start-here.md) | What is this, how do I run it, what do the words mean? |
| 1 | [Vision](01-vision/vision.md) | Why does this game exist and for whom? |
| 2 | [Design Pillars](01-vision/pillars.md) | What must every feature reinforce? |
| 3 | [Game Design Document](02-game-design/gdd.md) | How does the game actually play? |
| 4 | [Technical Design Document](03-technical/tdd.md) | How is it built? |
| 5 | [Roadmap](05-production/roadmap.md) | In what order do we build it? |
| 6 | [Milestone 0.1](05-production/milestone-0.1-vertical-slice.md) | What exactly is in the current slice? |

## Full catalogue

### 01 — Vision

- [vision.md](01-vision/vision.md) — high concept, audience, references, success criteria
- [pillars.md](01-vision/pillars.md) — the four non-negotiable design pillars

### 02 — Game design

- [gdd.md](02-game-design/gdd.md) — the master game design document
- [core-loop.md](02-game-design/core-loop.md) — moment-to-moment and long-term loops
- [world-design.md](02-game-design/world-design.md) — city structure, districts, current 31 × 31 map
- [mission-design.md](02-game-design/mission-design.md) — mission template, JSON schema, checkpoints/failure, and the "First Job" spec
- [controls.md](02-game-design/controls.md) — input scheme and accessibility
- [economy.md](02-game-design/economy.md) — money sources, sinks, and tuning
- [ui-ux.md](02-game-design/ui-ux.md) — HUD, menus, and feedback rules

### 03 — Technical

- [tdd.md](03-technical/tdd.md) — engine, runtime architecture, systems, budgets
- [architecture.md](03-technical/architecture.md) — module map, scenes, signals, collision layers
- [melee.md](03-technical/melee.md) — combo/block/grab/throw state machine, target contract, tests
- [firearms.md](03-technical/firearms.md) — pistol aim/fire/reload, hitscan, headshots, reactions, tests
- [cover.md](03-technical/cover.md) — cover sampling, low/high classification, cover-agent states, drill
- [police-heat.md](03-technical/police-heat.md) — per-district heat, patrol response, search states, PITs, arrests, wanted persistence, HUD
- [world-generation.md](03-technical/world-generation.md) — districts, block kinds, buildings, storefronts, enterable interiors, upper floors, determinism
- [scale-and-texel-audit.md](03-technical/scale-and-texel-audit.md) — recorded metre and texel-density contract for people, doors, streets, vehicles, and surfaces
- [world-streaming.md](03-technical/world-streaming.md) — 196-cell streaming, hysteresis, budgets, and the production plan
- [ai-traffic.md](03-technical/ai-traffic.md) — ambient traffic and graph-navigating pedestrians
- [audio.md](03-technical/audio.md) — buses, volume settings, pause mixer, and the sound library
- [settings.md](03-technical/settings.md) — audio/camera/accessibility preference files, pause actions, persistence
- [save-system.md](03-technical/save-system.md) — save schema, versioning, migration
- [coding-standards.md](03-technical/coding-standards.md) — GDScript style and review rules
- [performance-budgets.md](03-technical/performance-budgets.md) — frame, memory, and content budgets

### 04 — Art & audio

- [art-bible.md](04-art-audio/art-bible.md) — visual identity and asset pipeline
- [audio-direction.md](04-art-audio/audio-direction.md) — sonic identity and implementation plan
- [asset-register.md](04-art-audio/asset-register.md) — provenance and licenses for every asset

### 05 — Production

- [roadmap.md](05-production/roadmap.md) — phases, milestones, and exit criteria
- [milestone-0.1-vertical-slice.md](05-production/milestone-0.1-vertical-slice.md) — current scope
- [backlog.md](05-production/backlog.md) — prioritized epics and stories
- [risk-register.md](05-production/risk-register.md) — what could go wrong and what we do about it
- [local-backup.md](05-production/local-backup.md) — local mirror, bundles, and archived test logs
- [workflow.md](05-production/workflow.md) — GitHub process, commits, reviews, releases
- [demo-build.md](05-production/demo-build.md) — three-platform demo export and packaging
- [definition-of-done.md](05-production/definition-of-done.md) — the quality gate
- [retrospective-0.1.md](05-production/retrospective-0.1.md) — what worked and what changes next

### 06 — Architecture decision records

- [0001 — Use Godot 4](06-adr/0001-use-godot-4.md)
- [0002 — Greybox vertical slice first](06-adr/0002-greybox-vertical-slice.md)
- [0003 — GDScript over C#](06-adr/0003-gdscript-over-csharp.md)
- [0004 — Procedural city for the slice](06-adr/0004-procedural-city-generation.md)
- [0005 — JSON save format](06-adr/0005-json-save-format.md)
- [0006 — Split licensing](06-adr/0006-split-licensing.md)
- [0007 — GitHub as the canonical remote](06-adr/0007-github-remote.md)
- [0008 — Authored per-axis street plan](06-adr/0008-authored-irregular-street-plan.md)
- [0009 — Title screen entry and shared settings panel](06-adr/0009-title-entry-and-shared-settings.md)
- [Template](06-adr/template.md)

### 07 — QA and release

- [test-plan.md](07-qa-release/test-plan.md) — test levels, smoke checklist, acceptance tests
- [release-checklist.md](07-qa-release/release-checklist.md) — step-by-step release gate
- [bug-triage.md](07-qa-release/bug-triage.md) — severity, priority, and response

## Documentation rules

1. **One topic, one file.** Link rather than duplicate.
2. **Keep it current.** A change that invalidates a document updates it in the same PR.
3. **Write for a beginner.** Explain jargon the first time it appears.
4. **Decisions get ADRs.** If we debate it for more than ten minutes, it gets a record.
5. **Status is explicit.** Each production document states whether it is proposed, active, or
   superseded.
