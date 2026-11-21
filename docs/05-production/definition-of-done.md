# Definition of Done

**Status:** Active
**Last updated:** 2026-11-14

A change is done only when every applicable item is true. No "done for now". If an item does not
apply, say why in the PR.

## Code

- [ ] The project launches and the affected feature works from a clean run.
- [ ] The change is tested by the author using the steps in the PR description.
- [ ] No new script errors or warnings in the Output panel.
- [ ] Public APIs are typed; naming follows the
  [coding standards](../03-technical/coding-standards.md).
- [ ] No magic numbers, deep node paths, or per-frame allocations in hot paths.
- [ ] Collision layers and masks are set explicitly and documented if changed.
- [ ] Save/load still works; new state is persisted or explicitly excluded.
- [ ] No debug prints, cheats, or commented-out code left behind.

## Testing

- [ ] Smoke checklist in the [test plan](../07-qa-release/test-plan.md) passes.
- [ ] Relevant acceptance tests are added or updated.
- [ ] Performance is measured if the change affects frame time; within budget.
- [ ] Tested at 1080p and at the default window size.
- [ ] Tested from a fresh save and from a loaded save.

## Documentation

- [ ] The GDD is updated if the design changed.
- [ ] The TDD/architecture is updated if the implementation changed.
- [ ] An ADR is added for a significant technical decision.
- [ ] The roadmap/backlog is updated if scope or priority changed.
- [ ] `CHANGELOG.md` has an entry under `Unreleased` or the target version.
- [ ] User-facing controls or behaviour changes are reflected in the README/docs.

## Repository

- [ ] Commits follow Conventional Commits and are logically grouped.
- [ ] The PR links the issue and describes what, why, and how it was tested.
- [ ] CI passes.
- [ ] The local mirror is current; the step bundle and logs are archived with
  `tools/local_backup.sh` ([local backup](local-backup.md)).
- [ ] No secrets, save files, build artifacts, or unregistered assets.
- [ ] The branch is squash-merged and deleted.

## Release-only additions

- [ ] Version bumped in `project.godot` and changelog.
- [ ] Release checklist completed.
- [ ] Tag pushed; Bitbucket Downloads entry created with notes and capture.
- [ ] Exported build tested on a clean machine.
- [ ] Known issues listed.

## Not required for every change

- Automated tests (when the system is not testable headlessly yet)
- Art polish
- Audio
- Localisation

But the absence must be a conscious decision, not an oversight. Record it as a known issue.
