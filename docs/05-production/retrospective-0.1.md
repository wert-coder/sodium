# Retrospective — Milestone 0.1

**Date:** 2026-11-15
**Milestone:** 0.1 — Vertical Slice
**Outcome:** Source-only preview released as `v0.1.0`. Playtests remain open as E1-11.

## What worked

- **Greybox first.** Engine primitives kept the city cheap to build and made gameplay problems
  visible instead of hiding them behind art.
- **One composition root.** `main.gd` stayed the only place that wires world, player, HUD, and
  mission. Debugging spawn order was straightforward.
- **Deterministic city seed.** Every screenshot and test ran against the same layout.
- **Headless integration test.** Twenty-four checks covered the mission, economy, save/load, and
  vehicle transitions. CI caught regressions immediately.
- **Repeatable capture.** The screenshot and demo harnesses turned "looks fine to me" into a
  reviewable artifact attached to the release.

## What did not

- **`--script` MainLoop has no autoloads.** The first screenshot runner failed because gameplay
  scripts referenced `GameState`. Testing through a real scene fixed it. Lesson: capture and test
  the same boot path players use.
- **Readability was an afterthought.** The first dusk pass hid the player and the road. Several
  lighting iterations were needed. A reference frame at the start of the milestone would have
  shortened that loop.
- **A fill light can become the subject.** The first camera fill produced a visible halo. Lower
  energy and a wider falloff solved it; subtlety is the whole point.
- **Prose duplicated constants.** The spawn-to-pickup distance was documented as 26 m while the
  build used 20 m. Design docs should derive numbers from the same table or code constants.
- **The first documentation commit was incomplete.** Most of the production bible stayed
  uncommitted until later. Smaller, complete commits would have been safer.
- **Silence made the slice feel unfinished.** Audio was correctly de-scoped, but it is the first
  thing a playtester notices. It should lead 0.2, not trail it.

## What changes in 0.2

1. **Audio foundation first.** Buses, settings, footsteps, engine loop, and UI sounds before new
   content.
2. **Pause and settings before playtests.** Testers need sensitivity, FOV, and volume control.
3. **Data-driven missions before mission count grows.** Content should not require editing the
   runner.
4. **Save v2 before persistence debt compounds.** Slots, atomic writes, and autosave while the
   state surface is still small.
5. **File issues during grooming.** Keep the near-term milestones populated; leave later epics in
   the curated backlog until they are ready.
6. **Re-capture the reference frames after every lighting or camera change.** The screenshots are
   part of the definition of done for visual work.

## Metrics

| Metric | Value |
| --- | --- |
| Automated smoke checks | 24, all passing in CI |
| Gameplay scripts | 12 |
| Drivable cars / ambient cars / pedestrians | 3 / 14 / 14 |
| Capture length | 34 seconds |
| Verified screenshots | 3 |
| Open issues after release | 21 across milestones 0.1–0.3 |
| Release type | Source-only pre-release (`v0.1.0`) |

## Open follow-ups

- E1-11 — three first-time playtests and a findings log.
- E2-1 — audio buses and settings.
- E2-3 — pause menu and player settings.
- #22 — sidewalk curb collision.
- #23 — mission-marker occlusion.
