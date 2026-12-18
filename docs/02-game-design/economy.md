# Economy

**Status:** Draft (0.5 slice values active)
**Last updated:** 2026-12-15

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
| Authored contract arc | $650–$1,200 for the five later contracts | Rising payouts for longer, hotter work; First Job remains the tutorial reward |
| Cash after first mission | $750 | Seed for the next phase |
| Death penalty | 10% of cash, capped at $500 | Damage exists; a knockout costs money without wiping progress |
| Ammo pack | $80 for 24 rounds | A small, repeatable sink that rewards preparation |
| Shop reserve cap | 240 rounds | Stops shop stockpiling from trivialising a session |
| Garage repair | $1.50 per missing condition point, $40 minimum, rounded up to $10; a wreck is recovered for the $150 maximum | A normal crash costs one ammo pack; a wreck costs most of a mission payout |
| Used car | $600 | Affordable after First Job ($750); the full-game target is $1,500 once payouts grow |
| Courier run | $200 per delivery | Repeatable side income; three runs buy the used car, one run covers a repair |
| Shakedown | $300 per debtor | Faster, higher-risk side income that draws police heat |
| Safehouse rest | Free | Heals to full, clears heat, and autosaves |
| Contact trust | +4 per delivery, +5 per collected debt, +6 per stolen car, −2 per failure; tiers at 20/50/80 | Saved relationship state with no cash value yet; the contract desk shows it |
| Shops | 3 walk-up services with paused panels | Ammo counter, garage repair bay, and used-car lot |

The E3-3 medical bill was the first sink. It charges once on respawn, never while the knockout
screen is up, and the $500 mission payout still proves reward feedback and save persistence.

E5-2 adds five authored contracts after First Job: The Short Straw ($650), Heavy Weather ($700),
The Quiet Part ($800), Rain Check ($900), and Last Light ($1,200). Each pays once on completion,
the catalog unlocks the next, and the payout plus completed set save with the game. The later
payouts make the $600 used car and a full repair comfortably reachable while leaving the repeatable
courier, theft, and shakedown boards as the steady income between contracts.

E4-1 adds two walk-up sinks in the safehouse plaza. The ammo counter sells only whole 24-round
packs, so a reserve with fewer than 24 free slots reports "nearly full" rather than selling a
partial pack. The garage reads the current vehicle's condition, quotes the scaled price in the
prompt, and repairs instantly on interact. Collisions with cars, walls, and curbs remove condition;
E4-8 turns that condition into engine wear, smoke, stalls, and panel persistence. The plaza is a
raised slab, so a marked service driveway on its west edge at `z = 45` ramps up from the road; the
garage and used-car lot are reached through that entrance, while the other curbs stay solid.

E4-2 adds a used-car lot beside the repair bay. The lot sells the **Marrow 4-door** for **$600**,
which is reachable after the $500 First Job payout; the full-game $1,500 target assumes the larger
mission rewards of later acts. Buying the car spawns it in the lot and persists ownership, paint,
and condition with the save. Loading returns the owned car to the lot, including when the save was
taken while driving, so persistence never depends on an arbitrary street position. Ammo, cash,
and the owned car are saved; ambient vehicle condition is session-only. E5-4 adds a paused shop
panel to all three walk-ups: ammo rows carry a box stepper and a multiplied total, the garage
offers repair/repaint/recover as applicable, and the lot confirms the car purchase with its
price. Disabled rows stay visible with the reason, so a full reserve or a short wallet explains
itself before the player commits.

E6-2 widens the lot to five drivable classes, keeping the **Marrow 4-door** sedan first at **$600**
and adding the **Vesper GT** coupe ($3,200), **Rook V8** muscle car ($4,500), **Hauler** van
($2,400), and **Wasp** motorbike ($900). The garage still holds one owned vehicle; the chosen class
is saved alongside its paint, condition, and panel damage, and older saves resolve to the sedan.
Chop-shop hand-overs scale by the delivered class: sedan $350, coupe $490, muscle $530, van $440,
bike $410.

E5-3 added two contacts with saved trust; E6-1 adds Mara (landlady) and Nell (bookkeeper) for Ash
Row, and E6-3 adds Hollis (foreman) and Wren (rail clerk) for Kilnworks. Rosa pays attention to
courier work and her contracts; Kade watches the chop shop, shakedown board, and his contracts;
Mara, Nell, Hollis, and Wren receive credit from their districts' contracts through each mission's
`giver`. Their scores move only from the job signals that already own the outcome, so a payout
cannot be counted twice and an expiry cannot be mistaken for a delivery. The contract desk's `CONTACTS` tab shows the score, tier, next threshold, and
lifetime counts; a tier reached during a job is written to the notification log without replacing
the job's own toast. Trust is a relationship record for now: job tiers, prices, and protection
will read it in later phases.

E4-3 adds a repeatable courier board on the east side of the plaza. A run pays **$200** for one
delivery and allows **three minutes**; the board chooses from six sidewalk drops around the centre
so the trip varies without sending the player into a building. The board immediately offers
another run after a delivery, but refuses to open a second one while a parcel is held. Expiry or
death loses the parcel and pays nothing, and the timer and active drop are saved so quitting
mid-run does not silently cancel or pay it. Three runs buy the used car; one run covers a typical
repair. The $200 payout remains a slice value to retune against the larger authored-contract
payouts.

E4-4 adds a repeatable chop-shop job on the east sidewalk at `(18.5, 60)`. The shutter pays **$350**
for a marked **Vulture GT** delivered to its 7 m lock-up within **four minutes**. Six curb spawns
around the centre keep the trip varied and outside buildings, and entering the target trips an
alarm that reports **25 heat** to the local district, so the drive back can draw patrol attention.
The shutter refuses a second theft and refuses while a courier run is active (the courier board
likewise refuses during a theft). Expiry, a lost car, or a knockout pays nothing. The active target,
timer, alarm, condition, position, and counters are saved, so quitting mid-run does not silently
cancel or pay it. Two thefts cover the $600 used car. Like the courier payout, $350 and four
minutes remain slice values to retune against the larger contract payouts.

E4-5 adds a repeatable shakedown board on the west sidewalk at `(-18.5, 60)`. The board pays **$300**
to hold one of six sidewalk debtors at gunpoint for **three seconds** within **5 m**, with a
**150-second** limit. Pressure builds only while the pistol is drawn and aimed; lowering it or
stepping away lets the debtor recover courage at 1.5× the fill rate. Completion pays once and
reports **20 heat** after the debtor calls the police. Shots, hurting the debtor, expiry, or a lost
mark cancel without pay; a knockout also pays nothing but does not count as a failed run. The
shakedown, courier, and theft boards are mutually exclusive. The active debtor, timer, pressure,
and completed/failed counters are saved, so quitting mid-run does not silently cancel or pay it.
The $300 payout sits between the courier and theft payouts: faster than a delivery, but it leaves
the player wanted in the district.

E4-8 makes condition a driving resource. A car keeps full power to **62%**, then fades toward a
**55% floor**; top speed fades below **70%** toward a **70% floor**; service brakes fade below
**55%** toward **70%**. Uneven side-panel damage adds up to a **0.16** steer pull toward the bent
corner, while a square hit tracks straight. Steam starts at **46%**, darkens into a heavy plume
below **22%**, and a hard hit at **26%** or lower can stall the engine for a **2.4 s** automatic
restart. The floors are deliberately high: a badly damaged car can still limp to the bay instead
of stranding the player. A wreck cannot be driven in and repaired like a normal car. The player
reports it on foot at the garage, pays the **$150** maximum quote, and the shell is replaced by a
clean car in the used-car lot. All four panel totals and the wreck flag are saved with ownership,
paint, and condition.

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
| Side job (delivery, theft, shakedown) | Repeatable | Low–medium | Medium |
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
2. ~~Should vehicle repairs be instant or timed?~~ **Resolved (E4-1):** instant with a small fee;
   waiting is not fun.
3. Are safehouses a one-time purchase or a rent? **Lean:** one-time purchase, upgrades optional.
   The slice safehouse is free and already clears heat, restores health, and autosaves.
4. Should the ammo counter sell partial packs near the reserve cap? **Lean:** keep whole packs for
   readable pricing; revisit if playtests show the refusal is confusing.
5. ~~Should shops appear on the city maps?~~ **Resolved (E5-4):** yes. The minimap shows the
   three plaza shops while they are inside its window, and the full map always shows all three
   with distinct ammo, garage, and car-lot glyphs.
6. ~~Should a destroyed owned car be lost permanently?~~ **Resolved (E4-8):** no. The burnt shell
   waits in the street and the garage recovers it for the $150 maximum quote, so a bad crash costs
   money and time but never silently deletes a $600 purchase.
