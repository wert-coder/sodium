# Release Checklist

**Status:** Active
**Last updated:** 2026-11-30

Use this for every tagged release. For 0.1, ignore the store/publish items and complete the
build, changelog, tag, and release notes.

## 1. Feature freeze

- [ ] All milestone acceptance criteria met.
- [ ] No new features merged after the freeze.
- [ ] Open issues triaged; blockers fixed or explicitly deferred with a milestone.

## 2. Code and content

- [ ] `main` is green in CI.
- [ ] Version bumped in `CHANGELOG.md` and (when applicable) `game/project.godot`.
- [ ] No debug prints, cheats, or test scenes in the build.
- [ ] No unregistered assets; asset register current.
- [ ] Licenses included in the build (`LICENSE`, `CREDITS.md`).
- [ ] Save migration tested for any schema change.

## 3. QA

- [ ] [Test plan](test-plan.md) smoke and acceptance suites pass.
- [ ] 30-minute soak test passes.
- [ ] Performance recorded and within budget.
- [ ] Clean-clone test on a fresh machine succeeds.
- [ ] Known issues documented in release notes.

## 4. Build

- [x] Export presets committed (`game/export_presets.cfg`).
- [ ] `tools/build_demo.sh` run for the release commit; archive sizes and checksums recorded.
- [ ] macOS build exported, signed/notarised if distributing outside the App Store. *(unsigned demo packages are built by `tools/build_demo.sh`)*
- [ ] Windows build exported and tested on Windows.
- [ ] Linux build exported and tested (if shipping).
- [ ] Build launched from a path with spaces/non-ASCII.
- [ ] No editor or project source required to run.
- [ ] Build size and checksums recorded.

## 5. Repository

- [ ] Changelog is accurate for this version.
- [ ] Docs match the build (controls, features, known issues).
- [ ] Screenshots/demo capture archived.
- [ ] Tag created: `git tag -a v0.1.0 -m "v0.1.0 — vertical slice"`.
- [ ] Tag pushed: `git push origin v0.1.0`.
- [ ] GitHub Release published with notes, known issues, and artifacts.
- [ ] `main` is tagged at the exact release commit.

## 6. Communication

- [ ] Release notes written for players, not just developers.
- [ ] Demo capture (30–60 s) uploaded.
- [ ] Known issues listed with workarounds.
- [ ] Next milestone shared.

## 7. Post-release

- [ ] Monitor issues for crash reports and regressions for 72 hours.
- [ ] Patch immediately for save corruption or launch failures.
- [x] Retrospective note added to the milestone document.
- [ ] Backlog and roadmap updated.

## Release notes template

```markdown
## Sodium vX.Y.Z — <name>

<One paragraph describing the release.>

### New
- …

### Improved
- …

### Fixed
- …

### Known issues
- …

### How to play
1. Download the build for your platform.
2. Unzip and run.
3. Read the controls in the README.

### Thanks
- …
```

## Release record — v0.1.0

| Field | Value |
| --- | --- |
| Date | 2026-11-14 |
| Type | Source-only vertical slice preview |
| CI | Import + 24-check headless smoke test: passing |
| Manual verification | Spawn, pickup prompt, driving, and save/load smoke test: passing |
| Capture | `docs/media/screenshot-spawn.png`, `screenshot-pickup.png`, `screenshot-car.png`; `sodium-v0.1.0-demo.mp4` (release asset) |
| Known limitations | See [milestone 0.1](../05-production/milestone-0.1-vertical-slice.md) |
| Playtests | Pending — tracked as E1-10 |
