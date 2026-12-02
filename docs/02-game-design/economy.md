# Economy

**Status:** Draft (slice values active)
**Last updated:** 2026-12-02

## Goals

1. Money creates **choices**, not grind.
2. Early money is scarce enough to matter; late money buys **access**, not power.
3. Every payout has a visible use within one session.
4. The player never needs to repeat a mission to afford the next story beat.

## Currencies

| Currency | Earned by | Spent on | Persistence |
| --- | --- | --- | --- |
| **Cash** | Missions, activities, selling goods | Vehicles, repairs, clothes, safehouses, bribes | Saved; lost on death |
| **Reputation** | Mission quality, favours, faction choices | Job access, prices, protection | Saved |
| **Favours** | Helping contacts | One-time problem solving (police, rivals, transport) | Saved |

The slice implements **cash only**.

## Slice economy (implemented)

| Value | Amount | Rationale |
| --- | --- | --- |
| Starting cash | $250 | Enough to feel like something, not enough to buy comfort |
| "First Job" payout | $500 | A clear, memorable first reward |
| Cash after first mission | $750 | Seed for the next phase |
| Death penalty | 10% of cash, capped at $500 | Damage exists; a knockout costs money without wiping progress |
| Shops | 0 | Not in slice |

The E3-3 medical bill is the first sink. It charges once on respawn, never while the knockout
screen is up, and the $500 mission payout still proves reward feedback and save persistence.

## Full-game economy targets

### Early game (hours 0–2)

- Player cash: $0–$2,000.
- Mission payouts: $300–$1,200.
- First meaningful purchase: a used car ($1,500) or a room ($2,000).
- No purchase should require more than **two** missions of saving.

### Mid game (hours 2–8)

- Player cash: $2,000–$25,000.
- Mission payouts: $1,500–$8,000.
- Purchases: garage, better cars, tools, clothes, safehouse upgrades.
- Prices rise faster than payouts; the player chooses a specialty.

### Late game (hours 8+)

- Player cash: $25,000+.
- Story missions pay $10,000–$50,000.
- Purchases: property, boats, helicopters, district access.
- Money becomes a score for self-directed play, not a gate.

## Sources and sinks

| Source | Frequency | Risk | Payout |
| --- | --- | --- | --- |
| Story mission | Scripted | Medium | High |
| Side job (delivery, theft) | Repeatable | Low–medium | Medium |
| Ambient event | Random | Variable | Small–medium |
| Street race | Optional | Medium | Medium |
| Selling a stolen car | Player-initiated | Medium | Low–medium |
| Collectibles | Exploration | Low | Small + unlock |

| Sink | Purpose | Example price |
| --- | --- | --- |
| Repairs | Recover from failure | $150–$800 |
| Ammo / tools | Consumable preparation | $50–$500 |
| Clothes | Identity / access | $100–$1,000 |
| Vehicle purchase | Movement upgrade | $1,500–$40,000 |
| Safehouse | Save point + storage | $2,000–$30,000 |
| Bribe | Remove heat | $500–$5,000 |
| Fast travel | Convenience | $20–$100 |

## Anti-inflation rules

- Mission payouts are fixed, not scaled to player wealth.
- No passive income large enough to trivialise missions.
- Expensive items are cosmetic or convenience, not power spikes.
- Property income is capped and tied to real-time play, not idle time.
- Death costs a percentage of carried cash, never stored cash.

## Telemetry (future)

- Median cash over time.
- Mission payout as a share of income.
- Time between purchase intent and purchase.
- Percentage of players who can afford the next story purchase after one mission.

No telemetry in the slice. All data stays local.

## Open questions

1. ~~Does the player lose carried cash on death, or pay a hospital fee?~~ **Resolved (E3-3):**
   a medical bill of 10% of cash on hand, capped at $500, charged on respawn.
2. Should vehicle repairs be instant or timed? **Lean:** instant with a small fee; waiting is not
   fun.
3. Are safehouses a one-time purchase or a rent? **Lean:** one-time purchase, upgrades optional.
