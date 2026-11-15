# Bug Triage

**Status:** Active
**Last updated:** 2026-11-14

## Severity (impact of the bug)

| Severity | Definition | Examples |
| --- | --- | --- |
| **S0 — Critical** | Prevents launch, loses data, or corrupts saves | Crash on start; save overwritten; player falls through the world permanently |
| **S1 — Major** | Core feature unusable or a blocker | Cannot enter vehicles; mission cannot complete; camera stuck |
| **S2 — Moderate** | Feature works but is significantly degraded | Camera clips through walls; traffic gridlock; UI overlaps |
| **S3 — Minor** | Cosmetic or low-impact | Typo; z-fighting; slight pop-in; small animation glitch |
| **S4 — Trivial** | Nitpick | Alignment by 1 px; wording preference |

## Priority (urgency of fix)

| Priority | Meaning | Response |
| --- | --- | --- |
| **P0** | Fix now; stop other work | Same day |
| **P1** | Fix in the current milestone | This week |
| **P2** | Fix in the next milestone | Scheduled |
| **P3** | Fix when convenient / batch | Backlog |
| **P4** | Won't fix | Closed with rationale |

Severity and priority are independent. A crash in an obscure debug path can be S0/P2 if players
cannot reach it; a typo in the main menu can be S3/P0 during a release.

## Triage process

1. **Reproduce** on `main` with a clean save.
2. **Classify** severity and priority.
3. **Search** for duplicates; link rather than duplicate.
4. **Record** build/commit, OS, steps, expected, actual, evidence.
5. **Assign** an owner and milestone.
6. **Label** area, type, and size.
7. **Fix** with a regression test or a manual reproduction note in the PR.
8. **Verify** on the fixed build and close.

## Release blocking rules

A release cannot ship with:

- Any open S0.
- Any open S1 with P0/P1.
- A save/load failure on any supported path.
- A crash reproducible in the first 10 minutes.
- Performance below the minimum target on the recommended spec.

S2 and below may ship if documented as known issues.

## Triage checklist

- [ ] Is it reproducible from a fresh launch and fresh save?
- [ ] Does it happen on the latest `main`?
- [ ] Is it a duplicate?
- [ ] Is it caused by a recent commit? (bisect if needed)
- [ ] Does it affect save data?
- [ ] Does it block the milestone?
- [ ] Is there a workaround?
- [ ] Does it need a regression test?
- [ ] Does it change docs or known issues?

## Triage log (slice)

| ID | Summary | Severity | Priority | Status |
| --- | --- | --- | --- | --- |
| T1 | Camera can clip at extreme angles near tall buildings | S3 | P3 | Deferred |
| T2 | Traffic passed through the player and other traffic | S3 | P2 | Fixed after v0.1.0: solid bodies + lane graph |
| T3 | Saving while driving restores on foot | S3 | P2 | Deferred to save v2 |
| T4 | No audio feedback for interactions | S2 | P1 | Deferred to 0.2 |
| T5 | Curbs and sidewalks had no collision | S3 | P2 | Fixed after v0.1.0: physical slabs + step-up |
| T6 | Traffic braked for the on-foot player and never turned | S3 | P2 | Fixed after v0.1.0: impact response + reservations |

## Writing a good bug report

```
**Build:** v0.1.0 / commit abc1234
**OS:** macOS 15.x, Apple M2
**Severity / Priority:** S1 / P0

**Steps**
1. Spawn.
2. Walk to the car at (-8, 0, 27).
3. Press F, then F immediately again.

**Expected**
Player exits and can walk.

**Actual**
Player is invisible and cannot move; camera stays at the car.

**Console**
E 0:00:12 player.gd:87 — Invalid access to property 'global_position' on a null instance.

**Evidence**
video.mp4
```
