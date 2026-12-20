# Police Heat and Response

**Status:** Implemented (E3-5 and E3-6, 0.3; pursuit and map pass 2026-12-04; shakedown heat 2026-12-05; cruiser crew deployment 2026-12-16; five-district Meridian pass 2026-12-20)
**Scope:** per-district heat, six visible foot patrols, investigate/search, foot pursuit, baton and
pistol attacks with aim wind-up and distance/speed accuracy, officer health and down/revive, one
loot drop per down, wanted-level pursuit cruisers, a lockdown roadblock, and the HUD readout.
Arrests, PIT manoeuvres, squad formations, and wanted-level persistence are out of scope.

## Heat model

Heat is tracked per district, not as a global star count. A crime adds heat to the district that
contains the crime position, and each district decays independently after a quiet period.

| Constant | Value | Meaning |
| --- | --- | --- |
| `MAX_HEAT` | 100 | Per-district cap |
| `GUNSHOT_HEAT` | 20 | Any pistol shot |
| `ASSAULT_HEAT` | 12 | Non-lethal hit on a pedestrian |
| `LETHAL_ASSAULT_HEAT` | 35 | Hit that leaves a pedestrian at zero health |
| `OFFICER_ASSAULT_HEAT` | 30 | Non-lethal hit on an officer |
| `OFFICER_DOWN_HEAT` | 60 | Officer is put down by a killing blow |
| `TheftJob.ALARM_HEAT` | 25 | Entering the marked theft car |
| `IntimidationJob.HEAT` | 20 | Completed shakedown; the debtor calls the police |
| `DECAY_DELAY` | 8 s | Quiet time before a district starts cooling |
| `DECAY_RATE` | 3 /s | Heat removed after the delay |
| `ALERT_THRESHOLD` | 20 | Tier 1, investigating |
| `WANTED_THRESHOLD` | 50 | Tier 2, wanted |
| `LOCKDOWN_THRESHOLD` | 80 | Tier 3, lockdown |

Tiers are presentation and response levels. The response count includes officers already on the
street; dispatch re-tasks the nearest available officers.

| Tier | Name | Response |
| --- | --- | --- |
| 0 | `CALM` | Patrols keep walking their home routes |
| 1 | `INVESTIGATING` | Two officers search the scene; they chase an armed or recently offending player on sight |
| 2 | `WANTED` | Three officers pursue with pistols drawn; one cruiser joins the road pursuit |
| 3 | `LOCKDOWN` | Six officers respond, two cruisers pursue, and one cruiser parks across the approach lane |

One gunshot reaches tier 1. Two shots reach 40 heat, three reach 60 and tier 2, and four reach 80
and tier 3. A non-lethal hit on an officer adds 30, so it escalates a quiet district straight to
wanted. Downing an officer adds 60 regardless of the tier, which almost always triggers a
lockdown response. Repeated reports re-task responders and extend the quiet delay.

Heat decays after 8 quiet seconds at 3/s. At tier 2 or 3 this gives the player a short window to
break line of sight before officers drop back to a baton response; once heat falls below 20 every
officer recalls to its home corner.

## District mapping

`CityGenerator.block_at_world()` finds the nearest X and Z block centres in the authored street
tables, and `district_at_world()` resolves the district from that block. District membership is a
spatial table rather than a radius rule: downtown and Lowline fill the centre and south seam,
residential owns the west and north, industry owns the east and south rail belt, and Meridian owns
the north-east corporate belt. This keeps heat attached to the place a crime happened without
adding a parallel map.

## Director

`PoliceDirector` is a `Node3D` created by `main.gd` after the city and player exist. It owns:

- the five heat values and decay timers;
- six `PoliceOfficer` nodes spawned at fixed sidewalk corners around the centre;
- the wanted-level `PoliceCruiser` fleet, including one static roadblock;
- crime counters, dispatch selection, perception, and the current player district.

Public API:

- `setup(city, player)` spawns the patrols and seeds the current district.
- `report_gunshot(position)`, `report_assault(position, lethal)`,
  `report_officer_attacked(position)`, and `report_crime(position, amount)` add heat and dispatch.
- `clear_heat()` resets every district, recalls every officer, retires every cruiser, and emits
  `heat_cleared`.
- `get_heat(district)`, `total_heat()`, `tier_for(district)`, `active_investigations()`,
  `engaged_officers()`.
- Signals: `heat_changed(district, value, tier)`, `district_changed(district)`,
  `officer_dispatched(district, officer)`, `officer_engaged(district, officer)`,
  `officer_down(district, officer)`, `cruiser_dispatched(district, cruiser)`,
  `roadblock_deployed(district, cruiser)`, `heat_cleared`.

Dispatch prefers officers whose home district matches the crime district, then falls back to the
whole pool. Responders are sorted by distance to the scene. Tier 1 sends two officers to
investigate; tiers 2 and 3 send three or six officers directly after the player, then top the
cruiser fleet up to the tier count.

`_update_perception()` runs every 0.2 s. A tier-1 officer notices the player within 26 m when the
player is visibly armed or committed a crime in the last 12 s, and pursues with a baton. At tier 2
or 3 the notice range is 45 m and no suspicion check is needed. A world-only ray confirms line of
sight before an officer engages.

## Officers

`PoliceOfficer` is a `CharacterBody3D` on collision layer 128 with mask 15 (world, player,
drivable cars, traffic). The player's on-foot mask includes the police layer, so officers are
solid and can be shot, punched, and grabbed. Officers do not collide with pedestrians.

Seven states replace the original four:

| State | Behaviour |
| --- | --- |
| `PATROL` | Pick a destination from its home patrol nodes, walk at 1.5 m/s, pause at nodes |
| `INVESTIGATE` | Walk to the graph node nearest the crime at 3.1 m/s |
| `SEARCH` | Stand and scan for 7 s with a small yaw sweep; show a `SEARCHING` label |
| `CHASE` | Close on the player at 4.4 m/s, repath every 0.8 s, and attack when in range |
| `STAGGER` | Absorb a hit for 0.25–0.35 s, then resume the chase |
| `DOWN` | Lie still for 25 s with collision disabled, then revive at the home corner |
| `RETURN` | Walk back to the home corner, then resume patrol |

Chase gives up beyond 55 m or after 5 s without line of sight. Giving up falls back to an
investigation at the last seen position, so officers sweep the area instead of freezing.

### Uniforms and liveries

All six officers use the same CC0 Tevy walker body, skeleton, and idle/walk clips as the player
and crowd, so the silhouette, stride, and reactions stay identical. `PoliceOfficer.Livery` selects
one of three duty kits at spawn: **patrol** (navy shirt, dark plate carrier, silver-blue trim),
**traffic** (navy shirt, hi-vis lime carrier with reflective chest, shoulder, arm, and calf bands),
and **sergeant** (white shirt, dark carrier, gold cap band, epaulettes, and rank trim). The livery
textures preserve the source skin, hair, and eyes, paint the forearms as exposed skin, and turn the
feet into black boots; `tools/generate_police_textures.py` rebuilds all three deterministically from
the pinned LOD1 GLB and crowd atlas. The director fixes the opening mix at four patrol, one traffic,
and one sergeant so every uniform is visible without waiting for a random roll; standalone officers
derive a livery from their setup seed. Each officer also gets one of four skin tones from the same
seed.

The dress kit is built from the shared walker: a tapered plate-carrier shell with front and back
panels, shoulder straps, badge, nameplate, chest radio and antenna, bodycam and lens, duty belt with
magazine and cuff pouches, holster and grip, baton holster, cargo pockets, trouser stripe, boot
shafts, collar, neck, ears, nose, eyes, brows, mouth, a peaked cap with band, crown, brim, and cap
badge, plus readable `POLICE` labels on the chest and back. Only six officers exist, so the extra
meshes stay off the crowd budget. `livery_name()` exposes the selected kit to the acceptance suite
and debug overlay.

Officers use the same upward-only `FootGrounding.ground_lift()` as the crowd, sampling the sidewalk
graph height so a patrol stepping from road to curb rises onto the slab. The police acceptance
scene drives `_animate_visual()` directly with physics disabled to check the RUN, HIT, DEATH, and
revive poses deterministically, independent of patrol movement. A killing blow stores the impact
direction and plays a 0.30 s authored fall; the body holds flat, then rises over the last 0.32 s
of the 25 s down timer so the revive starts from an upright pose.

Each officer has 52 health. A body shot deals 26, a headshot deals 52, and a punch deals melee
damage, so two body shots, one headshot, or a short fist combo puts an officer down. Wounded
officers show a billboard health strip. A downed officer disables collision, hides the health
strip and weapons, and emits `downed` once; the director uses that signal to add
`OFFICER_DOWN_HEAT` and dispatch reinforcements. After 25 s the officer revives at full health on
its home corner.

Each down drops one `LootPickup` near the body unless the same officer already dropped one this
cycle. The roll is 65% ammo and 35% pistol: ammo adds 12 reserve rounds, while a pistol adds a
pistol with 24 reserve rounds and auto-equips it. The pickup glows, bobs and spins, collects on
proximity with a toast, and expires after 45 s.

Weapons are tier-driven: tier 1 carries a baton, tiers 2 and 3 draw a pistol. A surviving hit
escalates that officer's personal engagement to tier 2 and turns it onto the attacker, even if the
district is still at investigating. A baton swing deals 9 damage at 2.3 m with a 1.25 s cooldown.

A pistol shot deals 8 damage at up to 24 m with a 0.9 s cooldown, muzzle flash, an `OmniLight3D`,
and a tracer from the muzzle to the target or miss point. Officers slow to 55% while firing and
face the target while shooting, even if the chase path bends around a corner. Shots fire only with
line of sight. Both weapons have greybox meshes parented to the officer visual and are hidden while
patrolling or down.

### Siren and road presence

Every dispatched cruiser starts a seamless 3D siren loop attached to the car. The loop is capped at
four simultaneous sources, follows the car through Godot's distance attenuation, and stops when the
cruiser is carjacked or retired. A pursuit that settles into its close-range hold plays a
positional tyre screech once, so the stop reads before the car fills the screen. The roadblock keeps
its siren and light bar running while parked. Both maps draw active cruisers as a red/blue diamond;
the minimap clamps distant cruisers to its edge, and a roadblock adds a pale crossbar. Carjacking a
cruiser removes it from the `police_cruisers` group, so its blip clears with the siren.

### Aim and accuracy

Police fire is intentionally not a guaranteed hit. Every officer has a 0.35 s aim wind-up before
the first shot after acquiring a target; losing sight drains the aim timer at twice the fill rate,
so ducking behind cover costs the officer the shot. The first timer after `pursue()` is randomized
up to half the wind-up so a squad does not fire in lockstep.

The hit chance starts at 65%, plus a per-officer skill bias of ±6% seeded at spawn:

| Modifier | Effect |
| --- | --- |
| Target within 8 m | +15% |
| Target 8–16 m | Linear falloff up to −22% |
| Target beyond 16 m | Full −22% penalty |
| Target moving faster than 4 m/s | Up to −18% at 10 m/s |
| Clamp | 30–85% |

A hit deals the normal 8 damage. A miss offsets the aim point sideways by 0.35–0.85 m and slightly
high or low, then traces the round past the target so the player sees it go by and can read the
danger. Misses increment `shots_missed`; hits increment `shots_hit`. A hit or miss also fires an
authoritative muzzle ray against the sight mask, so a wall or car between the muzzle and the aim
point blocks the round even if the officer's chest-level line-of-sight check was clear.

`debug_accuracy_override` is a test seam: `-1` uses the model, `0` forces a miss, and `1` forces a
hit. Production input never touches it. The acceptance suite uses it to test both branches
deterministically and separately exercises the real distance/speed curve.

## Pursuit cruisers and roadblocks

`PoliceCruiser` extends the ambient `TrafficCar`, so it reuses the lane graph, lane offsets,
turning, sensors, collision response, and player-impact handling. It is removed from the `traffic`
group and added to `police_cruisers`, which keeps civilian carjacking from accidentally stealing a
responder. It keeps the same 1.8 × 4.3 m body and collision layer as traffic.

A cruiser spawns on the lane nearest the player, 48–66 m away, facing back toward them. The
director tests each of eight lane candidates with a body-sized shape query against the world,
parked cars, traffic, and officers, and spaces multiple cruisers at least 18 m apart. Pursuit
spawns prefer entering from behind the player; the roadblock prefers a point ahead of the
player's facing.

| Mode | Behaviour |
| --- | --- |
| Pursuit | 17.5 m/s, ignores signals and intersection reservations, scores the three forward turns by the exit point nearest the player, and flashes the roof light bar |
| Roadblock | Parked across the approach lane with physics disabled, speed zero, and the light bar still running |

At wanted the director keeps one pursuit cruiser alive. Lockdown keeps two pursuits and one
roadblock; the first lockdown dispatch spawns the block, and a later lockup does not stack another
one. A 0.5 s refresh retires cars beyond 260 m and tops the fleet back up from a nearby lane, so a
pursuit does not stall because one car was left behind. When the highest district tier falls below
wanted, every cruiser is retired. `clear_heat()` retires the fleet immediately.

A pursuit car that pulls up within 14 m of a stopped suspect brakes to a halt and puts its crew on
the street: two patrol officers step out at the car's flanks and join the foot pursuit, while the
cruiser holds the scene with its light bar running. Each car deploys once, and the director caps the
whole roster at twelve officers, so a long siege cannot grow without bound. A shunted cruiser still
takes a collision yaw nudge, but the kick is clamped to 0.45 rad/s so a car wedged between bumpers
cannot pirouette. While a wanted or lockdown chase is active, that district's heat timer is pinned
instead of decaying; tier-1 investigations still wind down on the normal quiet timer.

Cruisers cost one lane-following body each, no pathfinding threads, and no new draw batches beyond
the shared car meshes and light bar. The light bar toggles two emissive materials and one
`OmniLight3D`; it has no shadow.

## Player damage

`PlayerController.take_firearm_hit(damage, impulse, hit_point)` accepts police fire. It applies a
short flinch capped at 0.6 m/s, subtracts health, plays the impact sound, updates the health bar,
and flashes a red full-screen overlay for 0.3 s. The baton uses the same idea through
`take_melee_hit`, capped at 0.85 m/s for 0.25 s. Repeated police hits therefore stagger the player
without pushing them down the street. A lethal hit uses the existing knockout, medical-bill, and
safehouse respawn flow. Police fire does not damage a player who is inside a vehicle; the car is
treated as hard cover in this pass.

## Crime wiring

`main.gd` connects the player's combat signals to the director:

- `TheftJob` reports a 25-heat car alarm through `report_crime()` the first time the player enters
  the marked car.
- `IntimidationJob` reports 20 heat through `report_crime()` when a shakedown is paid; the debtor
  calls the police after handing over the cash.
- `FirearmController.shot_fired` reports a gunshot at the player position.
- `FirearmController.hit_landed` and `MeleeController.hit_landed` report pedestrian assaults and
  officer assaults. Lethality is read from `melee_health()` after the hit.
- `PoliceOfficer.downed` is reported by the director itself, so a killing blow cannot be counted
  as both an assault and a down.
- `PlayerController.respawned` clears heat, so death ends the response.
- `Safehouse.player_entered` clears heat, restores health, and shows the matching summary toast.
  With no health lost it reports `Heat cleared — safehouse`; a wounded rest reports
  `Safehouse — rested, heat cleared` after the autosave toast.

Gunshots at the training dummy still count as gunshots, which is intentional: firing in the city
has consequences even when the target is not a person.

## HUD

The HUD adds a compact police panel under the cash readout:

- state line: current district and tier name, coloured teal/amber/orange/red;
- a 0–100 heat bar;
- a numeric `n / 100 HEAT` line.

`set_police_district()` changes the displayed district. `set_police_heat()` ignores updates for
other districts, because heat is local to where the player is standing. `main.gd` re-sends the
current district's values when the player crosses a boundary. The damage overlay sits under the
rest of the HUD so it tints the scene without hiding labels.

## Tests

- `game/tests/police_test.tscn` adds 256 checks: tier math, district mapping and clamping, six
  patrol spawns, the three liveries and full duty kit, heat accumulation/cap/cross-district routing,
  decay timing, dispatch counts, patrol/investigate/search/return states, chase movement, aim
  wind-up, distance/speed accuracy falloff, forced hit/miss branches, muzzle-cover blocking,
  `shots_missed`, baton and pistol attacks, officer health/damage, down/revive, health strip, one
  loot drop per down, pickup kind and placement, wanted and lockdown cruiser dispatch, pursuit
  closing distance, close-range holding and facing, crew deployment and the twelve-officer roster
  cap, shunted-cruiser spin cap, lane spawning, signal bypass, light bar, siren start/stop and
  carjack silencing, hard-stop tyre cue, roadblock parking and cross-lane yaw, fleet retirement,
  clear/recall, HUD district filtering (including the Ash Row, Kilnworks, and Meridian readouts),
  the five-district heat tables, and main-scene gunshot, officer-assault, officer-down,
  player-damage, safehouse, and HUD wiring.
- The smoke suite now runs 551 checks with police director, patrol, graph, combat health, melee
  contract, police collision layer, HUD hitmarker, positional combat audio, siren lifecycle,
  minimap/full-map police blips, gunshot-heat, shakedown-heat, clear-heat, and firearm first-person
  wiring checks; the police acceptance scene covers loot drops.
- The firearm acceptance scene adds 195 checks, including pistol hitscan against police, two-shot
  officer downs, camera recoil, ejected casings, police loot, aimed-pistol panic, positional
  impacts, the HUD hitmarker, and the first-person viewmodel.
- The full local gate is verify + smoke 551 + melee 143 + firearm 195 + death 76 + cover 48 +
  economy 684 + streaming 16 + police 256 + world 1,109 + damage 196 + ambient 54 + radio 131 +
  story 249 + vehicle_class 374 + the 60 s traffic soak.
- `--screenshot=officers` captures the patrol, traffic, and sergeant liveries side by side with the
  full duty kit and readable `POLICE` tabs.
- `--screenshot=police` captures a wanted standoff with two officers, drawn pistols, a wounded
  officer's health strip, and the HUD tier.
- `--screenshot=pursuit` captures a lockdown roadblock across the lane with two pursuit cruisers
  closing, their minimap blips, and the HUD at 100 heat.
- `--screenshot=deployment` captures a holding cruiser with its light bar on and its crew of two
  officers stepping out with pistols drawn while the HUD shows WANTED heat.

## Tuning notes

- A single shot now produces a clearly visible response instead of only a search. Three shots
  raise the wanted tier, which keeps a short firefight from immediately becoming a lockdown.
- Officers are intentionally fragile enough that a player can win a straight fight, but a down
  adds 60 heat and summons the rest of the district.
- Decay is deliberately slow enough to leave time to leave the district, and fast enough that a
  quiet street returns to calm in about half a minute.
- Six officers keep the response visible around the centre without adding meaningful frame cost.
- Police accuracy is deliberately imperfect: close, slow targets are the most dangerous, while a
  sprinting player at range sees roughly one round in three land. The 0.35 s wind-up gives a
  visible beat to break line of sight, and the miss tracer makes near-misses readable instead of
  silent.
- E3-6 builds the road response on this heat and officer API rather than adding a second crime
  tracker or a parallel combat health system. E3-7 adds the cruiser siren loop and hard-stop tyre
  cue on the same dispatch lifecycle, with the loop stopping on carjack or retirement. The
  remaining combat-audio work is a manual headphone pass for panning and distance falloff, plus
  clearer roadblock readability at 1080p.
