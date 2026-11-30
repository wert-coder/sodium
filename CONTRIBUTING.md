# Contributing to Nightfall City

Thanks for helping build the city. This project is a small, documentation-first production. The
rules below exist so a solo developer and an AI agent can work on it months apart without losing
context.

## Before you start

1. Read [`docs/00-start-here.md`](docs/00-start-here.md) and [`docs/05-production/workflow.md`](docs/05-production/workflow.md).
2. Check the issue you are working on. If there is no issue, create one from a template.
3. Confirm the work belongs to the current milestone in
   [`docs/05-production/roadmap.md`](docs/05-production/roadmap.md). Avoid gold-plating.

## Setup

```bash
git clone https://github.com/wert-coder/nightfall-city.git
cd nightfall-city
# Open game/project.godot in Godot 4.7.2 and press F5.
```

The repository is private during pre-1.0 development; collaborators need access to the
`wert-coder/nightfall-city` repository.

Recommended editor: Godot's built-in editor. Optional: `gdformat` / `gdlint` if you have
`gdtoolkit` installed.

## Branching

`main` must always launch and be playable.

| Type | Pattern | Example |
| --- | --- | --- |
| Feature | `feat/<issue>-<slug>` | `feat/42-vehicle-damage` |
| Fix | `fix/<issue>-<slug>` | `fix/57-camera-clip` |
| Docs | `docs/<slug>` | `docs/save-format` |
| Chore | `chore/<slug>` | `chore/ci-import-check` |

Small documentation and typo changes may go directly to `main` if they do not touch gameplay.

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/):

```
feat(vehicles): add handbrake drift
fix(camera): stop spring arm clipping through walls
docs(gdd): define mission structure
chore(ci): cache Godot download
```

Rules:

- One logical change per commit.
- Imperative mood: "add", not "added".
- Reference the issue in the body: `Refs #42`.
- Never commit secrets, tokens, or personal save files.
- Commits that change behavior update `CHANGELOG.md`.
- Commits that change a design or technical decision add or amend an ADR in `docs/06-adr/`.

## Pull requests

- Fill in the PR template.
- Keep PRs under ~400 changed lines when practical.
- Include a screenshot or short recording for visible changes.
- List the manual test steps you performed.
- Link the issue (`Closes #42`).
- CI must pass (the `CI` workflow in GitHub Actions).
- A PR is merged only when it meets the
  [Definition of Done](docs/05-production/definition-of-done.md).

## Code style

- GDScript, tabs for indentation, `snake_case` files and functions, `PascalCase` class names.
- Static typing for all public APIs (`func enter_car(car: Vehicle) -> void:`).
- One responsibility per script; prefer composition over inheritance.
- Node lookups via `@onready` and exported references, not deep `get_node("../../..")` paths.
- Use signals for cross-system events, direct calls for parent-child coordination.
- No magic numbers in gameplay code; put tuning values in `@export` or named constants.
- Comment *why*, not *what*.

Full rules: [`docs/03-technical/coding-standards.md`](docs/03-technical/coding-standards.md).

## Art and audio

- Follow the [art bible](docs/04-art-audio/art-bible.md) and
  [audio direction](docs/04-art-audio/audio-direction.md).
- Source files (`.blend`) belong in `art-source/` outside the Godot project; exports (`.glb`) go
  in `game/assets/`.
- Every imported asset is registered in
  [`docs/04-art-audio/asset-register.md`](docs/04-art-audio/asset-register.md).
- Third-party assets must have a redistributable license. No exceptions.

## Documentation

- Design changes update the GDD.
- Architecture changes update the TDD and add an ADR.
- Scope changes update the roadmap, backlog, and risk register.
- Use plain language. If a term is unfamiliar, add it to the glossary in
  [`docs/00-start-here.md`](docs/00-start-here.md).

## Testing

- Run the game and follow the smoke checklist in
  [`docs/07-qa-release/test-plan.md`](docs/07-qa-release/test-plan.md).
- For systems work, test save → quit → load.
- Record known failures as issues with reproduction steps instead of hiding them.

## Reporting bugs

Use the bug report template. Include:

- What you expected.
- What happened.
- Exact reproduction steps.
- Godot version and OS.
- Console output (`Output` panel) and, if relevant, the save file.

## Community

Be direct, kind, and specific. See [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
