# ADR-0007 — GitHub as the canonical remote

- **Status:** Accepted
- **Date:** 2026-11-30
- **Updated:** 2026-12-02 — renamed to Sodium and made public.
- **Deciders:** Project lead
- **Related:** [local backup](../05-production/local-backup.md), [workflow](../05-production/workflow.md), [release checklist](../07-qa-release/release-checklist.md)

## Context

Sodium needs one canonical, off-machine home for history, tags, releases, issues, pull
requests, and CI. The project previously used a temporary hosting arrangement while its original
GitHub account was unavailable. That arrangement is retired: it added a second workflow, a second
CI configuration, and links that did not match the repository the project actually uses.

The GitHub repository `wert-coder/sodium` is available, public, and under the project
lead's control. It contains the full history, both release tags, the v0.1.0 demo, and the current
source-only pre-release.

## Decision

Use GitHub as the single canonical remote and collaboration surface:

- `origin` is `https://github.com/wert-coder/sodium.git`.
- `main` tracks `origin/main`.
- CI runs through GitHub Actions in `.github/workflows/ci.yml`.
- Issues, pull requests, milestones, and releases live on GitHub.
- Release assets are attached to GitHub Releases.
- The local bare mirror, bundles, and archived logs remain mandatory; GitHub does not replace
  them.

The repository is public during pre-1.0 development. Anyone can clone it, file issues, and open
pull requests; maintainers review contributions.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Local-only | No hosted dependency | No off-machine backup, no PR/CI/release hosting | Rejected |
| Keep the earlier host | Already configured | Split workflow, unused CI, stale links, public exposure | Rejected |
| GitHub | Full history already present, Actions, Releases, public repo, familiar workflow | Tied to one provider | **Chosen** |
| Self-hosted Git | Full control | Operational burden and no managed CI | Rejected |

## Consequences

### Positive

- One remote, one CI system, one issue tracker, and one release page.
- Standard `git push origin main` works again.
- Releases can carry source snapshots, test evidence, checksums, and the demo capture.
- The local mirror remains an independent recovery path.

### Negative / accepted costs

- The project depends on GitHub availability and account access.
- Public-repository Actions minutes are free, but CI still depends on GitHub.
- Old links to the suspended account remain historical and are not recoverable.

### Follow-ups

- Keep `main` green in GitHub Actions.
- Publish future tags as GitHub Releases with checksums.
- Keep the repository public and review branding before the public-playtest milestone.

## Review date

At the next milestone boundary, or if GitHub becomes unavailable.
