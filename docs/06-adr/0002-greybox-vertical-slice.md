# ADR-0002 — Build a greybox vertical slice first

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [Milestone 0.1](../05-production/milestone-0.1-vertical-slice.md)

## Context

The long-term vision is a large open-world game. Attempting production art, story, or a large map
before proving the core loop would consume the available time and hide design failures behind
pretty assets. The team has limited experience with the genre's production demands.

## Decision

Build a **greybox vertical slice** first: one small city, primitive art, walking, driving, one
mission, and save/load. Do not start production art, audio, or additional districts until the
slice meets its exit criteria.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Greybox slice | Fast to build, tests the fun, cheap to change, shippable demo | Ugly; not marketable yet | **Chosen** |
| Art-first demo | Attracts attention, motivates | Expensive, locks design, hides core problems | Rejected |
| Full design then build | Thorough, fewer rewrites | No evidence the loop works; analysis paralysis | Rejected |
| Huge map prototype | Ambition | Dilutes focus, performance risk, no complete loop | Rejected |

## Consequences

### Positive

- The riskiest questions (movement, driving, mission flow, save) are answered early.
- Every later phase builds on a proven spine.
- Documentation and CI exist before complexity.

### Negative / accepted costs

- Screenshots are not representative of the final game.
- Some systems will be rewritten (traffic, missions) rather than scaled.

### Follow-ups

- Record a 60-second capture of the slice for the milestone review.
- Use playtest feedback to tune movement and mission pacing before art.
- Move to production art only after the sandbox phase's exit criteria.

## Review date

Milestone 0.1 review.
