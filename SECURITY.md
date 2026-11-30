# Security Policy

This is a game project, but it still has a few security-relevant surfaces.

## Supported versions

Only the latest `main` branch is supported.

## Reporting a vulnerability

Do **not** open a public issue for a vulnerability. Contact the maintainer through the GitHub
profile listed on the repository. If private vulnerability reporting is available for the
repository, use Security → Report a vulnerability. Include:

- A description of the issue and its impact.
- Steps to reproduce.
- The affected version or commit.
- Any suggested fix.

You can expect an acknowledgement within 7 days.

## In-scope concerns

- Secret or token leakage in the repository or CI logs.
- Arbitrary code execution through save files, imported assets, or mods (when modding exists).
- Malicious third-party assets or plugins.
- Build or release pipeline compromise.

## Out of scope

- Cheating in a single-player game.
- Crashes caused by intentionally corrupting local files without a security impact.
- Vulnerabilities in Godot itself (report those to the Godot project).

## Secrets

No credentials belong in this repository. `GH_TOKEN`, signing keys, and store credentials must
live in CI secrets or a local `.env` file that is git-ignored. If a secret is committed,
rotate it immediately and rewrite history before pushing.
