# Local Backup

**Status:** Active
**Last updated:** 2026-11-21
**Code:** `tools/local_backup.sh`, `.githooks/post-commit`

Bitbucket is the shared remote, but it is not the only copy. Every commit is mirrored to a bare
repository on the same machine, and each production step also writes a self-contained bundle and
archives its test logs. This keeps history recoverable when Bitbucket is unavailable, an account is
suspended, or the working tree is damaged.

## What is stored

| Path | Contents |
| --- | --- |
| `~/Projects/nightfall-city-backups/nightfall-city.git` | Bare mirror of every branch, tag, and remote-tracking ref |
| `~/Projects/nightfall-city-backups/bundles/*.bundle` | Timestamped full-history bundles |
| `~/Projects/nightfall-city-backups/logs/<timestamp>/` | Test logs and a manifest for one step |

The backup root is outside the repository, so logs and bundles are never committed. Override it
with `NIGHTFALL_BACKUP_ROOT` if the projects folder moves.

## Commands

```bash
# Mirror refs, write a bundle, and archive selected logs
./tools/local_backup.sh \
  /path/to/smoke.log \
  /path/to/melee.log \
  /path/to/firearm.log \
  /path/to/streaming.log

# Enable the automatic post-commit mirror for this clone
git config core.hooksPath .githooks
```

The hook only updates the bare mirror. Run `tools/local_backup.sh` after a finished step to add
the bundle and logs.

## Restore

```bash
# Full working copy from the local mirror
git clone ~/Projects/nightfall-city-backups/nightfall-city.git nightfall-city-restored

# Or from one bundle, without the mirror
git clone nightfall-city-YYYYMMDD-HHMMSS.bundle nightfall-city-restored
```

Verify a bundle with `git bundle verify <file>`. The mirror is a normal Git repository, so
`git log`, `git fsck`, and `git show` work directly against it.

## Rules

- The mirror is a safety copy, not a replacement for Bitbucket. Push to the shared remote when it
  is available.
- Logs must stay outside the repository. Never archive saves, settings, credentials, tokens, or
  personal data.
- Run the backup after every committed step and before any risky operation.
- A missing or unverified bundle is a failed backup. Check the script output.
