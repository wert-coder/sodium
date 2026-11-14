# ADR-0006 — Split licensing for code and creative work

- **Status:** Accepted
- **Date:** 2026-11-14
- **Deciders:** Project lead
- **Related:** [LICENSE](../../LICENSE), [Asset register](../04-art-audio/asset-register.md)

## Context

The project should be easy to share, study, and redistribute. A single license is simpler, but
code and creative assets have different reuse expectations: developers benefit from permissive
code, while art and writing benefit from attribution. The name should remain protected.

## Decision

Use split licensing:

- **Code:** MIT.
- **Original art, audio, and writing:** CC BY 4.0.
- **Name, logo, and brand:** all rights reserved.
- **Third-party assets:** original license, recorded in the asset register.

## Options considered

| Option | Pros | Cons | Verdict |
| --- | --- | --- | --- |
| All MIT | Simplest, maximum reuse | Art can be reused without credit; brand unprotected | Rejected |
| All proprietary | Control | No community reuse; harder to collaborate | Rejected |
| Split licensing | Clear reuse rules, attribution for art, brand protected | Slightly more complex | **Chosen** |
| GPL for code | Strong copyleft | Deters contribution and embedding | Rejected |

## Consequences

### Positive

- Contributors know exactly what they can reuse.
- The project can be mirrored, modded, and studied.
- The brand cannot be used to imply endorsement.

### Negative / accepted costs

- Contributors must check which license applies to a file.
- Third-party asset licenses add administrative work.
- CC BY requires attribution plumbing for derivative works; we will provide a credits file.

### Follow-ups

- Add a `CREDITS.md` before the first public release.
- Include license texts in exported builds.
- Keep the asset register current; no unregistered assets.

## Review date

Before any public release or crowdfunding campaign.
