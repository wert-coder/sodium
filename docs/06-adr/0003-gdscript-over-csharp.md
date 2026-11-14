# ADR-0003 — GDScript over C# for the slice and sandbox

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [Coding standards](../03-technical/coding-standards.md)

## Context

Godot supports GDScript and C# (.NET). The project needs fast iteration, readable code for an
AI-assisted workflow, and enough performance for a modest city. The developer is new to game
development, and build/compile friction is a real risk to momentum. The .NET build of Godot is a
larger download and adds toolchain requirements.

## Decision

Use **GDScript** for gameplay and tooling. Keep C#/GDExtension as a measured escape hatch for
specific hotspots if profiling proves it necessary.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| GDScript | Zero setup, fast iteration, first-class Godot integration, readable | Slower for heavy computation; dynamic typing risks | **Chosen** |
| C# | Strong typing, faster CPU-bound code, better tooling | .NET install, compile step, marshalling friction, fewer examples for Godot 4 | Rejected for now |
| Mixed | Best of both | Two languages, build complexity, inconsistent style | Deferred |

## Consequences

### Positive

- Immediate edit-run loop and simple onboarding.
- Code is compact and easy to review.
- No external SDK requirement for contributors.

### Negative / accepted costs

- CPU-heavy systems (crowds, large-scale AI) may need optimisation or native code later.
- Refactoring is less safe than with a compiled static language; we mitigate with typing, small
  files, and tests.

### Follow-ups

- Enforce static typing on public APIs.
- Profile before porting anything.
- If a system exceeds its CPU budget after optimisation, isolate it behind an interface and port
  only that system.

## Review date

After profiling the first 60-agent crowd and traffic simulation.
