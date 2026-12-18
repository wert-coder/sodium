# ADR-0004 — Procedural city for the vertical slice

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [World design](../02-game-design/world-design.md), [TDD](../03-technical/tdd.md)

## Context

The slice needs a city large enough to drive through, dense enough to read as urban, and
repeatable enough to test. Hand-modelling every building before the gameplay loop is proven would
take weeks and lock in a layout we cannot yet evaluate. The slice also has no art budget.

## Decision

Generate the slice city **at runtime from a deterministic seed** using engine primitive meshes:
5×5 blocks, 40 m plots, 14 m roads, 1–4 buildings per block. Keep the generator separate from
gameplay so production can replace it with authored cells without touching player, vehicle, or
mission code.

> **Update (E2-12):** the grid grew to 31 × 31 blocks. The runtime-procedural decision, the
> deterministic seed, and the separation from gameplay are unchanged.
>
> **Update (E6-3 prerequisite):** the uniform pitch was replaced by authored per-axis block and
> road tables. The city is still generated at runtime from a deterministic seed and still
> separates layout from gameplay; see [ADR-0008](0008-authored-irregular-street-plan.md).

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Runtime procedural | Fast, repeatable, no assets, easy to tune | Repetitive, no authored composition | **Chosen for slice** |
| Hand-authored blocks | Better composition and identity | Slow, premature art decisions | Deferred |
| Hybrid kits + generation | Best production path | Needs art pipeline first | Future |

## Consequences

### Positive

- Zero art dependency; the slice can ship immediately.
- Deterministic seed makes bugs reproducible.
- Layout parameters are tunable in code.
- Proves performance of a block-based city early.

### Negative / accepted costs

- Visual repetition and no landmarks beyond height/colour.
- Not representative of final level quality.
- Generation code is temporary and must not become the production level pipeline by accident.

### Follow-ups

- Production replaces runtime generation with authored 128 m cells assembled from kits.
- Keep the generator as a **test harness** for streaming, AI, and performance.
- Add landmark rules before any public demo beyond the slice.

## Review date

Start of the core sandbox phase.
