# Core Loop

**Status:** Active
**Last updated:** 2026-12-14

The core loop is the repeated pattern of play. It exists at three time scales: seconds,
minutes, and hours. Every system must feed at least one of them.

## The loop at a glance

```mermaid
flowchart LR
    A[Explore the city] --> B[Notice an opportunity]
    B --> C[Prepare: route, vehicle, tools]
    C --> D[Execute the job]
    D --> E{Outcome}
    E -->|Success| F[Get paid + reputation]
    E -->|Failure| G[Lose cargo / heat / time]
    F --> H[Upgrade and unlock]
    H --> A
    G --> C
```

## Loop 1 — Moment to moment (0–30 seconds)

**Question the player asks:** *Can I do this, right now, and does it feel good?*

- Move, sprint, jump, vault (future).
- Enter a car, accelerate, brake, handbrake, drift.
- Look at the world: landmarks, traffic, signage, weather.
- Receive feedback: engine pitch, tyre slip, footsteps, camera response, HUD changes.

**Design rules**

- Input latency under 100 ms perceived.
- Camera never fights the player; collision pulls in, then recovers smoothly.
- Every failure has a readable cause.
- No animation or UI may block control for more than 100 ms outside cutscenes.

## Loop 2 — Encounter (2–15 minutes)

**Question:** *How do I approach this job, and can I adapt?*

1. **Notice** — marker, call, ambient event, or a place that looks interesting.
2. **Approach** — choose route and vehicle; scout the location.
3. **Execute** — interact, steal, drive, talk, fight, escape.
4. **Resolve** — payout, consequence, world reaction.
5. **Return** — drive back, or chain into the next opportunity.

**Reward cadence**

| Time | Reward |
| --- | --- |
| 10–30 s | Feedback: speed, sound, near-miss, pedestrian reaction |
| 1–3 min | Discovery: shortcut, shop, viewpoint, ambient event |
| 3–10 min | Mission beat: package secured, escape started, payout |
| 10–20 min | Unlock: new contact, vehicle, district access |

## Loop 3 — Session (20–90 minutes)

**Question:** *What did I change in the world today?*

- Complete one to three missions.
- Make a purchase that changes movement or access.
- Learn a route, a district, or a character.
- Save and stop at a natural point (safehouse, after payout).

**Session exit criteria:** the player can stop at any safehouse and feel "that was a good run".
No daily login, no timed event pressure.

## Loop 4 — Campaign (8–12 hours, full game)

**Question:** *Who am I becoming in this city?*

- Reputation with contacts and factions opens job tiers.
- The city's power map changes after story missions.
- Safehouses and garages accumulate visible progress.
- The ending reflects the player's dominant relationships, not a binary meter.

## Slice loop (what exists now)

```
Spawn on a road at dusk
  → Explore the 31×31-block city
  → Notice the yellow package marker 20 m away
  → Walk or drive there
  → Press E to collect
  → Follow the green delivery marker
  → Press E to deliver
  → Receive $500, a Rosa trust gain, and a completion message
  → Free roam / save / load
```

The original slice intentionally started without combat and police so that the **movement →
vehicle → mission → save** spine could be judged on its own. Combat, cover, and a first-pass
police response have since been layered on that spine. Courier runs, car theft, and shakedowns
now feed two saved contact relationships, and the contract desk's `CONTACTS` tab makes that
progress legible without adding a quest log of its own. If the core loop is not pleasant, adding
combat will not save the game.

## Loop health metrics (to instrument later)

| Metric | Target | Why |
| --- | --- | --- |
| Time to first input | < 3 s from launch | Perceived responsiveness |
| Time to first mission | < 90 s | Onboarding clarity |
| Mission completion rate | > 80% in playtests | Difficulty and clarity |
| Free-roam session share | > 40% | Pillar 3 (every trip is a story) |
| Save/load round-trip | 100% in CI smoke test | Trust |
| Crash-free sessions | > 99.5% | Baseline quality |

## Anti-loops (things we refuse to add)

- Waiting for a timer to finish.
- Repeated fetch quests with no variation.
- Inventory management as the core verb.
- Grinding for currency at a fixed spawn.
- Punishing travel time with no fast-travel option.
