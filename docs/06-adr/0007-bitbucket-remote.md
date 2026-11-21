# ADR-0007 — Move the shared remote to Bitbucket

- **Status:** Accepted
- **Date:** 2026-11-21
- **Deciders:** Project lead
- **Related:** [local backup](../05-production/local-backup.md), [workflow](../05-production/workflow.md)

## Context

The original GitHub account was suspended, so the shared remote became unavailable for pushes,
pull requests, issues, releases, and CI. The complete history still exists in the working clone
and in the local bare mirror, but a shared remote is needed for collaboration and off-machine
redundancy.

Bitbucket Cloud is available at `oopencode/nightfall-city`, and SSH authentication already works
from the development machine. The repository is empty, so the first push establishes the new
history without a merge.

## Decision

Make Bitbucket Cloud the primary shared remote:

- `origin` is `ssh://git@ssh.bitbucket.org/oopencode/nightfall-city.git`.
- `github` remains configured as an inactive archive remote until the account is restored.
- The local bare mirror and bundles remain mandatory; Bitbucket does not replace them.
- CI runs through Bitbucket Pipelines. The GitHub Actions workflow stays in the tree so the
  project can move back or run on a new GitHub account without rewriting it.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| Stay local-only | No new service | No shared backup, no PR/CI hosting | Rejected |
| Wait for a new GitHub account | Keeps existing workflow | Blocks collaboration and CI indefinitely | Rejected |
| Bitbucket Cloud | SSH already works, private repo, Pipelines, free tier | Smaller community, pipeline minutes, migration work | **Chosen** |
| Self-hosted Git | Full control | Operational burden and no managed CI | Rejected |

## Consequences

### Positive

- History, tags, and future work have an off-machine home again.
- Pull requests and CI return without waiting for GitHub.
- The local mirror keeps working exactly as before.

### Negative / accepted costs

- Issue history, releases, and demo links on GitHub are unavailable until the account is restored.
- Bitbucket Pipelines has its own configuration and build-minute budget.
- Documentation and links that said "GitHub" must be updated.
- The old GitHub release asset for the v0.1.0 demo is not reachable; the local MP4 in `dist/`
  remains the source until it is uploaded to Bitbucket Downloads.

### Follow-ups

- Port open issues and milestones to Bitbucket.
- Upload the v0.1.0 demo to Bitbucket Downloads and update the README link.
- Verify the first Bitbucket pipeline run.
- Revisit GitHub only if the account is restored or Bitbucket becomes a blocker.

## Review date

At the next milestone boundary, or when the GitHub account is restored.
