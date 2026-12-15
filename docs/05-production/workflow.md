# Production Workflow

**Status:** Active
**Last updated:** 2026-11-30

This is how work moves from idea to `main`. It is deliberately lightweight: enough structure to
stay sane, not enough to become a second job.

## 1. Sources of truth

| Question | Source |
| --- | --- |
| What are we building? | [Vision](../01-vision/vision.md) and [GDD](../02-game-design/gdd.md) |
| How is it built? | [TDD](../03-technical/tdd.md) and [architecture](../03-technical/architecture.md) |
| What is next? | [Roadmap](roadmap.md) and GitHub milestones |
| What exactly is done now? | [Milestone doc](milestone-0.1-vertical-slice.md) |
| Why did we choose this? | [ADRs](../06-adr/) |
| What is broken? | GitHub issues |

## 2. GitHub structure

GitHub hosts the canonical repository, pull requests, issues, Actions, and Releases. The local
mirror and bundles are independent recovery copies; see
[ADR-0007](../06-adr/0007-github-remote.md).

### Issue fields

| Field | Values |
| --- | --- |
| Kind | `bug`, `feature`, `task` |
| Priority | `P0: critical`, `P1: high`, `P2: normal`, `P3: low` |
| Area | selected in the issue form: `player`, `vehicles`, `world`, `ai`, `mission`, `ui`, `save`, `build` |
| State | open or closed, with optional `status:blocked`, `status:needs-review`, or `status:good-first-issue` |

The P0–P3 shorthand in the backlog maps to GitHub priority labels: P0 = critical, P1 = high,
P2 = normal, P3 = low.

### Milestones

- **M0 — Foundation** (closed)
- **M0.1 — Vertical slice**
- **M0.2 — Core sandbox foundations**
- **M0.3 — Combat**
- **M0.4 — Economy and city life**
- **M0.5 — Production district**
- **M1.0 — Release**

### Issue lifecycle

```
Backlog → Ready → In progress → In review → Done
```

- **Ready** means acceptance criteria are written and the work is understood.
- **In progress** means one issue at a time per person.
- **In review** means a PR exists and CI passes.
- **Done** means merged, tested, documented, changelog updated.

## 3. Branch and commit flow

```
main ──●────●────●────●────●──→
        \        /
         ●──●──●   feature branch (small, short-lived)
```

1. Pull `main`.
2. Create a branch: `feat/42-vehicle-damage`.
3. Commit in small logical steps using Conventional Commits. The local post-commit hook mirrors
   each commit to the bare backup; see [local-backup.md](local-backup.md).
4. Push and open a PR on GitHub (draft early if you want feedback).
5. GitHub Actions must pass.
6. Self-review the diff before requesting review.
7. Squash-merge with a conventional title.
8. Delete the branch.

### Commit types

`feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`.

Scope examples: `(player)`, `(vehicles)`, `(world)`, `(save)`, `(hud)`, `(ci)`.

## 4. Pull request rules

- One concern per PR. Refactors separate from behaviour changes.
- Description includes: what, why, how tested, screenshots (if visual), risks.
- Link the issue: `Closes #42`.
- Update docs and changelog in the same PR.
- No unrelated formatting churn.
- No secrets, binaries without registration, or generated files.
- If the change is a technical decision, add/amend an ADR.

## 5. Definition of Ready (before starting)

- [ ] The outcome is described in one sentence.
- [ ] Acceptance criteria are testable.
- [ ] The design is decided (or the spike is time-boxed).
- [ ] Dependencies are known.
- [ ] The milestone is current.
- [ ] The work is small enough to finish in ≤ 3 days; if not, split it.

## 6. Definition of Done

See [definition-of-done.md](definition-of-done.md). Short version: runs, tested, documented,
changelog, CI, pushed.

## 7. Releases

- **Versioning:** SemVer. `0.x` during development; `1.0.0` at release.
- **Tags:** `v0.1.0`, annotated, pushed with the release commit.
- **Release notes:** from `CHANGELOG.md`, with a demo capture and known issues.
- **Artifacts:** exported builds attached to a GitHub Release (once export presets exist). The
  three-platform demo pipeline is documented in [demo-build.md](demo-build.md).
- **Checklist:** [release-checklist.md](../07-qa-release/release-checklist.md).

## 8. Weekly rhythm

| Day | Activity |
| --- | --- |
| Monday | Choose the week's milestone slice from the backlog; update issues |
| Midweek | Build, test, commit; ask for feedback early |
| Friday | Playable build, changelog, risk review, push, demo capture |
| Milestone end | Acceptance review, retrospective, roadmap update, tag |

## 9. Documentation discipline

- Docs live with the code and change in the same PR.
- A document that is no longer true is a bug.
- Use the templates; do not invent structure per document.
- Keep the [index](../README.md) current.

## 10. AI-assisted work

This project is developed with an AI agent. Rules:

1. The human owns design decisions, scope, and final review.
2. The agent may scaffold, write docs, implement, and run checks.
3. Every agent-generated change is reviewed and tested like any other contribution.
4. The agent must update this documentation when it changes behaviour.
5. No agent may add dependencies, assets, or licenses without human approval.
6. Commit messages and PR descriptions must be accurate, not aspirational.

## 11. Communication

- Async by default: issues and PR comments.
- Decisions that affect scope or architecture get an ADR or a milestone note.
- Blockers are raised immediately; do not sit on a broken `main`.
- `main` is sacred: if it breaks, fixing it outranks all other work.
