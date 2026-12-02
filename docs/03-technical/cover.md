# Cover Queries and Cover AI

**Status:** E3-4 implemented
**Last updated:** 2026-12-02

## Scope

E3-4 adds the combat foundation that future police and armed NPCs will use:

- `CoverQuery` samples nearby static geometry and scores points that break a threat's line of
  sight.
- `CoverAgent` is a small state machine that runs to the best point, crouches behind low cover,
  re-checks the sight line, and returns home when the threat clears.
- A non-hostile **cover drill** near the safehouse makes the behaviour visible: firing the pistol
  alerts a trainee, who takes cover behind two concrete barriers.

It does **not** add player cover snapping, enemy gunfire, suppression, or pathfinding around long
walls. The query is reusable, and the agent is deliberately simple enough to replace with a
perception/combat brain later.

## Query

`game/scripts/combat/cover_query.gd` is a pure, static helper. Callers pass a
`PhysicsDirectSpaceState3D`, the actor's ground position, and the threat's **eye** position.

For each candidate point it:

1. Samples two rings around the actor (2.0 m and 3.5 m, 16 steps each).
2. Ray-casts down to find a floor; points without a floor are rejected.
3. Overlap-tests a 0.38 m sphere to reject points inside walls, barriers, or cars.
4. Traces from the threat eye to crouch height (0.85 m) and standing height (1.65 m).
   - Low ray blocked, standing ray clear → **low cover** (crouch).
   - Both rays blocked → **high cover** (stand).
   - Low ray clear → not cover.
5. Scores the point by distance from the actor, distance from the threat, and high-cover bonus.
6. Sorts by score, removes points closer than 1.0 m to a better point, and returns at most six.

Collision masks:

| Query | Mask | Contents |
| --- | --- | --- |
| Sight line / clearance | `1 \| 4 \| 8` | Static world, drivable cars, traffic |
| Floor | `1` | Static world |

Threats closer than 2.5 m are rejected because there is no useful reaction time. The default
query measured about **0.15 ms** in the headless cover suite, against a 4 ms acceptance gate.

`is_protected()` re-runs the crouch ray for an existing point, so an agent can cheaply notice when
a threat has moved around its cover.

## Agent

`game/scripts/combat/cover_agent.gd` is a `CharacterBody3D` with no attacks:

| State | Behaviour |
| --- | --- |
| `IDLE` | Stands at home, faces the original yaw |
| `SEEK` | Queries every 0.55 s, moves directly to the best point at 4.5 m/s |
| `COVER` | Crouches for low cover or stands for high cover; re-checks every 0.75 s |
| `PINNED` | No cover found: crouches in place and retries the query |
| `RETURN` | No threat: walks home, stands, and emits `home_reached` |

`alert(target, duration)` gives the agent a threat and a timeout. The demo refreshes that timeout
on every shot; future perception code can refresh it while the target is visible. When the timeout
expires or `clear_threat()` is called, the agent returns home. If the threat moves more than 2.5 m
or the chosen point stops blocking the sight line, the agent re-queries.

Signals (`cover_selected`, `cover_reached`, `cover_abandoned`, `home_reached`) keep HUD, audio, and
tests outside the state machine.

## Cover drill

`game/scripts/combat/cover_drill.gd` builds the safehouse training bay at `(12, 0.13, 42)`:

- A 4.2 × 1.05 × 0.55 m low barrier.
- A 2.6 × 2.2 × 0.6 m high barrier.
- A trainee with a 6 s alert timeout.
- A billboard sign explaining the drill.

`main.gd` positions the drill and connects `player.firearm.shot_fired` to `alert()`. This keeps the
main scene as wiring, not cover rules.

## Tests

`game/tests/cover_test.tscn` runs **48 checks**:

- Low/high classification, sight-line protection, result cap, score ordering, dedupe, floor and
  body clearance.
- Direction changes (a barrier behind the actor is not cover) and the 2.5 m threat buffer.
- Query budget.
- Agent alert, movement, crouch, cover arrival, signals, query counter, and return home.
- Pinned fallback with no cover.
- Main-scene integration: drill, two barriers, trainee, player binding, and shot alert.

Run it with:

```bash
~/Applications/Godot.app/Contents/MacOS/Godot --headless --path game res://tests/cover_test.tscn
```

## Known limitations

- Direct steering, not navmesh pathfinding. A long wall between the agent and cover can pin it.
- Cover is sampled at query time; a car that drives away leaves a stale point for up to 0.75 s.
- No peeking, blind fire, suppression, or squad coordination.
- The player cannot snap to cover yet.
- The trainee is a non-hostile demo actor; it is not in the firearm or melee target masks.
