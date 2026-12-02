# Police Heat and Patrols

**Status:** Implemented (E3-5, 0.3)
**Scope:** per-district heat, six visible foot patrols, investigate/search response, HUD readout.
Pursuit driving, arrests, roadblocks, shooting, and wanted-level persistence are out of scope.

## Heat model

Heat is tracked per district, not as a global star count. A crime adds heat to the district that
contains the crime position, and each district decays independently after a quiet period.

| Constant | Value | Meaning |
| --- | --- | --- |
| `MAX_HEAT` | 100 | Per-district cap |
| `GUNSHOT_HEAT` | 14 | Any pistol shot |
| `ASSAULT_HEAT` | 10 | Non-lethal hit on a pedestrian |
| `LETHAL_ASSAULT_HEAT` | 25 | Hit that leaves a pedestrian at zero health |
| `DECAY_DELAY` | 6 s | Quiet time before a district starts cooling |
| `DECAY_RATE` | 2 /s | Heat removed after the delay |
| `ALERT_THRESHOLD` | 12 | Tier 1, patrol alert |
| `WANTED_THRESHOLD` | 45 | Tier 2, wanted |
| `LOCKDOWN_THRESHOLD` | 75 | Tier 3, lockdown |

Tiers are presentation and response levels:

| Tier | Name | Response |
| --- | --- | --- |
| 0 | `CALM` | Patrols keep walking their home routes |
| 1 | `PATROL ALERT` | One officer is sent to search the scene |
| 2 | `WANTED` | Two officers are sent |
| 3 | `LOCKDOWN` | Three officers are sent |

A single gunshot therefore enters `PATROL ALERT`. A killing blow after a shot pushes the same
district toward `WANTED`. Repeated reports re-task responders and extend the quiet delay.

## District mapping

`CityGenerator.block_at_world()` converts an XZ position to clamped block coordinates using the
same 54 m pitch as the city, and `district_at_world()` resolves the district from that block.
The existing district rule is unchanged: downtown inside roughly 3.5 blocks, commercial to 8.5,
residential to 14, and industrial outside that. This keeps heat attached to the place a crime
happened without adding a parallel map.

## Director

`PoliceDirector` is a `Node3D` created by `main.gd` after the city and player exist. It owns:

- the four heat values and decay timers;
- six `PoliceOfficer` nodes spawned at fixed sidewalk corners around the centre;
- crime counters, dispatch selection, and the current player district.

Public API:

- `setup(city, player)` spawns the patrols and seeds the current district.
- `report_gunshot(position)`, `report_assault(position, lethal)`, and
  `report_crime(position, amount)` add heat and dispatch.
- `clear_heat()` resets every district, recalls every officer, and emits `heat_cleared`.
- `get_heat(district)`, `total_heat()`, `tier_for(district)`, `active_investigations()`.
- Signals: `heat_changed(district, value, tier)`, `district_changed(district)`,
  `officer_dispatched(district, officer)`, `heat_cleared`.

Dispatch prefers officers whose home district matches the crime district, then falls back to the
whole pool. Responders are sorted by distance to the scene. `tier` decides how many officers are
sent, capped by the pool size.

## Officers

`PoliceOfficer` is a `CharacterBody3D` on collision layer 128. It follows the shared
`SidewalkGraph` and has four states:

| State | Behaviour |
| --- | --- |
| `PATROL` | Pick a destination from its home patrol nodes, walk at 1.5 m/s, pause at nodes |
| `INVESTIGATE` | Walk to the graph node nearest the crime at 3.1 m/s |
| `SEARCH` | Stand and scan for 7 s with a small yaw sweep; show a `SEARCHING` label |
| `RETURN` | Walk back to the home corner, then resume patrol |

A search emits `investigation_started`, then `investigation_finished` when the timer expires;
returning home emits `patrol_resumed`. Officers do not shoot, arrest, or collide with the player
or pedestrians in this pass. The officer visual is a navy capsule with a skin-tone head, dark cap,
gold badge, and a label that only appears while searching.

## Crime wiring

`main.gd` connects the player's combat signals to the director:

- `FirearmController.shot_fired` reports a gunshot at the player position.
- `FirearmController.hit_landed` and `MeleeController.hit_landed` report an assault only when the
  target is in the `pedestrians` group. Lethality is read from `melee_health()` after the hit.
- `PlayerController.respawned` clears heat, so death ends the response.
- `Safehouse.player_entered` clears heat and shows `Heat cleared — safehouse`.

Gunshots at the training dummy still count as gunshots, which is intentional: firing in the city
has consequences even when the target is not a person.

## HUD

The HUD adds a compact police panel under the cash readout:

- state line: current district and tier name, coloured teal/amber/orange/red;
- a 0–100 heat bar;
- a numeric `n / 100 HEAT` line.

`set_police_district()` changes the displayed district. `set_police_heat()` ignores updates for
other districts, because heat is local to where the player is standing. `main.gd` re-sends the
current district's values when the player crosses a boundary.

## Tests

- `game/tests/police_test.tscn` adds 102 checks: tier math, district mapping and clamping,
  six patrol spawns, heat accumulation/cap/cross-district routing, decay timing, dispatch counts,
  officer patrol/investigate/search/return states, clear/recall, HUD district filtering, and
  main-scene gunshot, assault, safehouse, and HUD wiring.
- The smoke suite grows to 412 checks with police director, patrol, graph, HUD, gunshot-heat, and
  clear-heat wiring checks.
- The full local gate is verify + smoke 412 + melee 144 + firearm 127 + death 76 + cover 48 +
  streaming 16 + police 102 + the 60 s traffic soak.

## Tuning notes

- Heat amounts are intentionally small enough that one shot produces a visible patrol response
  without immediately escalating to a citywide lockdown.
- Decay is deliberately slow enough to leave time to leave the district, and fast enough that a
  quiet street returns to calm in under a minute.
- Six officers keep the response visible around the centre without adding meaningful frame cost.
- The next step, E3-6, is a pursuit director. It should build on this heat API rather than adding
  a second crime tracker.
