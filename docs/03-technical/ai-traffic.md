# AI and Traffic

**Status:** Active for the slice; target design is proposed
**Last updated:** 2026-12-18

## Current implementation (0.1 + post-release polish)

### Traffic cars

- Spawned by `CityGenerator` on the correct right-hand lane. The lane offset scales with the
  carriageway width: `clamp(width × 0.214, 2.5, 3.3)` m from the road centre (3.0 m on the 14 m
  core roads).
- Follows a small lane graph built from the per-axis `CityGenerator.road_centers_x` /
  `road_centers_z` and road-width arrays: each car drives to a lane point short of the next
  intersection, then continues straight or takes a random turn.
- Turn mix is 55% straight, 25% right, 20% left. Corners use a quadratic Bezier through the point
  where the two lane lines meet, so cars stay on asphalt instead of cutting the corner.
- `TrafficDirector` owns first-come-first-served reservations for every intersection. A car
  requests one 20 m out and releases it after clearing the exit. A denied car creeps to the stop
  line and waits, so two perpendicular turns can never deadlock the box.
- Signals use a fixed 24-second cycle per intersection: 9 s north-south green, 2 s yellow, 1 s
  all-red, 9 s east-west green, 2 s yellow, 1 s all-red. A deterministic per-intersection offset
  keeps the whole city from changing phase in unison.
- Cars stop 1.6 m short of the stop line on red and release any intersection reservation while
  they wait, so the cross street can use the box. Yellow is a commit decision: a car within 13 m
  of the centre continues, anything farther stops. Once inside the 10 m box a car always clears
  rather than stopping across traffic.
- Two emissive masts per intersection show the state: top lamp north-south, bottom lamp
  east-west, updated at 10 Hz. Pole and head meshes are batched with `MultiMesh`; lamps are
  unshadowed. Masts are decorative and have no collision.
- `F3` (or `--traffic-debug`) toggles a developer overlay: lane centre lines, each car's remaining
  path (green moving, yellow braking, red waiting, magenta detour), and a colour-coded marker per
  intersection. It builds nothing while hidden.
- Moves with `move_and_slide()` on collision layer 8, masking world, player, drivable cars, and
  other traffic.
- `CitySchedule` drives the ambient pace: +10% during the morning/evening commute, -12% after
  dark, and a further ×0.82 on a fully wet road. The spot beam is only drawn at night or in
  heavy weather, so daytime traffic does not pay for 48 extra lights.
- Wraps to the opposite edge at ±842 m (city extent + 12 m), then plans its next leg from there.
- Solid against the player, drivable cars, and other traffic.
- A 9 m forward `RayCast3D` brakes for the world, drivable cars, and other traffic; the red tail
  lamps brighten while braking. The sensor deliberately masks out the player layer, so traffic
  never pre-brakes for someone standing in the road.
- A stationary obstruction confirmed for 0.15 s starts a local detour when the car is mid-block.
  The car probes a 9 m body-sized box on the centre-line side first (a normal left-hand overtake),
  then the curb side if that is occupied, and swings 2.6 m over at a 6 m/s cap. It rejoins the lane
  8 m past the obstruction. A detour only starts if it can finish before the stop line, so a car
  blocked just short of an intersection waits instead of swinging across the box.
- If a car is already stopped too close to turn out, a 4.5 m rear sensor must be clear before it
  backs up for 1.3 s at 2.2 m/s and retries with more room. `detours_taken` and
  `stuck_recoveries` count the two behaviors for the soak and debug tools.
- A car whose forward sensor finds another `TrafficCar` holding a red light or an intersection
  reservation treats it as a queue: the check walks up to twelve cars ahead, so followers do not
  overtake a queue into the junction. Moving traffic is followed normally rather than overtaken.
- On body contact with the player, the car reports its impact speed and direction.
  `PlayerController.hit_by_vehicle()` applies knockback and damage, with a short cooldown so one
  bumper cannot drain health across many frames. At zero health the player respawns on the south
  street. The car sheds speed on impact and keeps moving.
- Car-to-car contact is resolved once by the first body to reach its post-move crash check.
  `VehicleImpact.closing_speed()` projects the relative velocity onto the contact normal, and the
  pair only reacts at 5 m/s or more, so two cars travelling together do not wear each other down.
  Both bodies then take the shared 4–28 condition damage on the panel at the contact point, receive
  opposite separation impulses, and add a yaw kick from the contact lever (a square hit does not
  spin; a corner hit does). The pair shares a 0.7 s cooldown so the second body cannot apply the
  same contact twice. Separation push is capped at 7 m/s, spin at 2.2 rad/s, and the loss-of-control
  window at 1.05 s.
- A hit player car loses throttle for the stun window while steering, brakes, and the chase-camera
  shake stay live. A hit traffic car leaves the lane graph, releases its intersection reservation,
  and coasts on the impulse and yaw until they decay, then resumes routing. The same `_coast_crash()`
  path lets a parked car be shunted without a driver. Three short-lived emissive sparks mark the
  contact point; a player-involved hit uses the non-positional crash mix, while an ambient shunt
  uses distance-attenuated voices so a crash across the district does not sound local.
- A recycled traffic car is repaired before it re-enters the near ring, so shunt damage and smoke
  state do not accumulate across a long session. Ambient condition is still session-only.
- Visual: layered chassis, hood, trunk, roof, bumpers, skirts, wheels, emissive head and tail
  lamps, one unshadowed spot beam per car, and a small driver silhouette behind the glass. The
  48-car fleet follows a deterministic 20-slot class pattern (13 sedans, 3 coupes, 1 muscle car,
  2 vans, 1 bike): sedans keep the imported GLB, while the other classes use procedural
  `VehicleBody` kits with matching collision boxes, lamps, and a rider on the bike. Carjacking a
  traffic car keeps its class and handling.
- The handling model accepts per-class power, brake, grip, steering, and damage-taken scales from
  `VehicleClass`; the sedan scales stay at 1.0, and ambient lane-following motion ignores the
  driven-car grip scales so traffic tuning is unchanged.

### Carjacking

- Ambient traffic and parked cars share the `Vehicle` base. `TrafficCar` adds the lane-following
  AI; `Car` is the parked player car.
- `PlayerController.try_enter_vehicle()` scans both `traffic` and `cars`, so every car on the road
  is a valid `F` target.
- Entering a `TrafficCar` calls `set_driver(true)`. The AI clears its path, releases its
  intersection reservation, disables the forward sensor, leaves the `traffic` group, joins
  `cars`, switches to collision layer 4, hides the driver silhouette, and caps inherited speed at
  6 m/s so the first seconds are controllable.
- The driver is spawned at the door as a fleeing `Pedestrian` on the sidewalk graph. It joins
  `pedestrians` and `melee_targets`, so it can be punched, grabbed, or thrown like any walker.
- Throttle, steering, braking, gravity, and engine audio then come from the shared `Vehicle`
  driving loop, so a stolen car handles exactly like a parked one.
- Every vehicle samples `WorldClock.wetness`. A driven car feeds it into the shared
  `VehicleDynamics` surface friction (dry `mu` 1.10, wet `mu` 0.74) and the 0.90 wet top-speed
  factor, so rain lengthens stopping distances and softens cornering grip instead of turning the
  car into ice. Ambient traffic keeps its cheap lane-following motion but slows and lights up in
  the same weather.
- Entering plays a 0.42 s door glide and exiting a 0.34 s glide, both on the pure
  `VehicleTransition` quadratic path from the pavement through the open door to the seat. The
  public riding state and driver handoff still flip on the first frame so saves, missions, and
  carjacking contracts stay immediate; only the body and camera move. The body is hidden and
  collision paused while entering, and the chase camera stays up until an exit steps clear.
- Exiting finds the walk-out spot on the entry side, the opposite side, or the nose/tail, using a
  downward ray for the pavement and a capsule query that rejects walls and props; a fixed offset
  is the fallback when every side is blocked. It then sets `driver = false`, stops the engine,
  zeroes speed, and leaves the car in `cars`; it can be entered again and does not rejoin ambient
  traffic.
- Crossing a shop/office doorway runs a 5 Hz threshold check; the camera eases inward by 0.75 m
  and down by 0.10 m at 4/s so the frame and lintel cannot clip the lens. Teleport, death,
  respawn, and a second enter cancel an active glide without leaving collision disabled.

**Purpose:** make the streets read as alive, physical, and navigable: traffic follows the grid
instead of sliding on rails, intersections resolve without gridlock, and a car that hits you is a
real event rather than a polite stop.

**Validation:** the smoke test asserts the sensor ignores the player layer, the director
grants/denies/releases reservations correctly, every signal phase (green, yellow, all-red,
repeat, per-intersection offset), the red/yellow stop rule, and a probe car that stops at a red
and proceeds on green. A second probe drives at a car-sized blocker on an empty lane, detours
inward without reversing, passes it, and stays out of the oncoming lane. The suite also checks
that masts and the debug overlay exist and toggle. Carjacking wiring is covered in the smoke
suite, and `melee_test.tscn` covers theft, sensor release, driver ejection, acceleration,
exit/re-entry, and punching the ejected driver.

The soak passes only if at least three cars and six pedestrians move in every half-second
window, traffic takes at least three turns, and neither cars nor pedestrians escape the bounds
or enter a building footprint. Before its run windows it places one blocker in an isolated lane
and requires the car to detour and clear it. Runs of a minute or longer must also record a signal
stop and a pedestrian crossing. The 30-second gate is the routine check; the 10-minute unattended
acceptance run uses:

```bash
Godot --headless --fixed-fps 60 --path game res://tests/traffic_soak.tscn -- --soak-seconds=600
```

`--fixed-fps 60` simulates the same physics ticks without waiting in real time. The current
30-second gate passes with 0 stalled windows, 66 turns, 152 signal stops, 0 ambient detours,
0 reverse recoveries, 160 pedestrians, and 29 pedestrian crossings; the forced-obstruction check
records one detour and a clean pass.

**Known limitations:**

- Detours require one clear side. A lane fully blocked by a wide obstruction still waits, and
  detours are skipped close enough to an intersection that they would end inside the box.
- The lane offset follows the carriageway width but is fixed outside detours; there is no
  destination-driven lane choice, merging, or high-speed overtaking.
- Signals are fixed-time, not demand-actuated, and there are no pedestrian signals.
- Turns are random per leg, not destination-driven.
- No horns or persistent skid marks.
- Ambient wreck damage is session-only and has no dent or plume visual; a destroyed traffic car
  leaves a persistent shell and drops out of the recycled fleet.

### Pedestrians

- A 160-walker `CharacterBody3D` pool shares one `SidewalkGraph` built by `CityGenerator`
  before any agent spawns. Twenty-four start on the centre block and its neighbours so the
  opening view and safehouse stay busy; 45% of the remaining spawns land within nine blocks of
  the centre and the rest fill the citywide grid.
- The pool is bounded by a local working set instead of simulating every walker. Walkers within
  115 m of the player simulate and animate; walkers beyond 165 m sleep; walkers beyond 220 m are
  hidden. The 50 m gap between the simulation and sleep thresholds is hysteresis, and the 55 m gap
  between sleep and the draw edge hides the state change inside fog.
- When fewer than 32 walkers are active, hidden dormant walkers recycle onto sidewalk nodes
  90–112 m from the player, six per 0.5 s. A recycled walker gets a full-health reset and a fresh
  route, while walkers that are held by melee, knocked down, or debug-placed are never recycled.
  The half-second refresh and small batch keep relocation out of the frame spike path.
- `CityGenerator.crowd_stats()` exposes total, active, visible, and relocation counters for tests.
  The smoke suite checks that distant walkers sleep, that a long move recycles hidden walkers into
  the local ring, and that the opening spawn crowd is captured before the player moves.
- The graph has four corner nodes per block (3,844 total), 1.5 m inside each block's own slab
  edges. Ring edges connect the corners around a block; crossing edges connect neighbouring blocks
  only at painted crosswalks. That yields 7,444 edges, including 3,600 crossings.
- A* pathfinding over node IDs (`find_path`), so a route between blocks always uses a
  crosswalk instead of jaywalking. The graph contains no randomness: the same block layout
  always produces the same nodes, edges, and paths.
- Each pedestrian owns a seeded `RandomNumberGenerator` for destination choice and idle
  duration. A fixed city seed therefore produces the same route and pause sequence on every
  run; the seed mixes the city seed, the spawn index, and the start node.
- Speed 1.2–1.8 m/s; the walker turns smoothly toward its movement direction and follows the
  slab height (0.12 m on sidewalks, 0.0 m on the road) at 1.2 m/s of vertical smoothing.
- `FootGrounding.ground_lift()` adds an upward-only correction against the sidewalk graph height,
  so a walker crossing a curb plants on the raised slab instead of hovering over it. The lift is
  capped at the curb height and never pushes a walker into the road; crowd agents do not cast
  per-foot rays.
- Collision layer 16, masking the drivable and traffic layers (`4 | 8`). Cars are solid, so a
  pedestrian cannot phase through a parked or moving car. The mask excludes the player and the
  traffic/player masks exclude pedestrians, so walkers never block a car or the player.
- Local avoidance steers around the player and cars within 2.2 m and 3.0 m respectively: a
  lateral push away from the obstacle plus a small radial shove, capped at 0.8 m, with an 85%
  speed reduction while avoiding. Nearby cars refresh at roughly 4 Hz; the refresh phase is
  seeded per pedestrian so the checks stay deterministic.
- Idle variation: a 16% chance to pause 1.0–3.2 s at an intermediate node, always a 0.6–2.2 s
  pause at the destination, and a small random yaw offset so idle walkers do not face in unison.
- `F3` adds the sidewalk graph to the overlay: blue ring edges, violet crossings, and cyan
  remaining pedestrian routes. Nothing is built while the overlay is hidden.
- Every walker joins `melee_targets` and implements the shared target contract: 30 health, punch
  and throw damage, grab/drop, directional hit reactions, a 4.5 s flee reaction, an authored
  0.30 s fall into a short grounded beat, a knocked-out state with collision disabled, and
  recovery after 12 s. A driver ejected from a carjacked traffic car uses the same class and
  contract.
- `Pedestrian.debug_place()` puts an agent on a known edge for screenshots and tests;
  `crossings_made` counts completed crossing edges for the soak metrics.

**Purpose:** make sidewalks read as a network rather than four looping decorations. Walkers
keep to the slabs, cross where the city paints stripes, and stay out of buildings and cars.

**Validation:** the smoke suite checks the 3,844 nodes, 7,444 edges, 3,600 crossings,
whole-graph connectivity, building clearance, deterministic graph and pathfinding, crosswalk use
between distant blocks, 160 pooled walkers with 32 active near the player, 24 starting around the
spawn and safehouse, movement over four seconds, bounds, a pedestrian blocked by a parked car, the
idle transition, local crowd recycling, aimed-pistol panic, crowd panic, and the avoidance helper.
The 30-second soak gate adds pedestrian movement windows, crossings, bounds, and a
building-penetration check; the current run records 66 turns, 152 signal stops, 29 crossings, and
zero stalled windows.

**Known limitations:**

- Pedestrians cross regardless of the light state and do not yet queue at corners.
- Avoidance is a local steering nudge, not a full crowd simulation; a blocked walker can be
  pushed onto the road edge.
- The crowd uses distance rings and pooling, but its visible ring now follows the night and rain
  schedule; it is not yet weighted by district character or landmark footfall.
  Walkers beyond 165 m are dormant and walkers beyond 220 m are hidden, and there is no
  per-district density weighting beyond the 45% central spawn split.

## Target design (core sandbox)

### 1. Road network

Author the city roads as a **lane graph**:

- Nodes at intersections and lane points.
- Edges carry lane index, direction, speed limit, and turn permissions.
- Each lane has a spline for smooth driving and a set of merge/exit connections.
- Traffic lights are controllers on intersection nodes with phase timing.

Runtime queries:

```gdscript
var path := lane_graph.find_path(from_lane, to_lane)
```

The graph is baked from the level tool and validated at build time (no dead ends, every lane
connects).

### 2. Vehicle AI

A traffic agent has:

| State | Behavior |
| --- | --- |
| `Cruise` | Follow lane at desired speed, keep distance |
| `Approach` | Decelerate for a slower agent or red light |
| `Stop` | Hold at stop line |
| `Turn` | Follow intersection spline |
| `Yield` | Wait for crossing pedestrians or priority traffic |
| `Avoid` | Steer around a temporary obstacle |
| `Panic` | React to gunfire, crashes, player ramming |

**Perception:** forward shape cast for vehicles, sphere overlap for pedestrians, ray to traffic
light. No full vision cones for ambient traffic.

**Decision cadence:** 5–10 Hz for path/state, per-frame for steering and speed. Distant agents
update at 1–2 Hz or are simulated statistically.

**Steering:** pure pursuit along the lane spline with speed-dependent lookahead; separation force
for same-lane agents; hard clamp to lane width to avoid drifting into buildings.

**Spawn/despawn:** at cell boundaries and off-camera lanes, never in view within 60 m. Despawn
fades out; respawn reuses the pool.

### 3. Pedestrians

- Sidewalk graph with crossing points.
- Schedule-based destinations: home, shop, work, transit stop.
- `NavigationAgent3D` for pathfinding; local avoidance for crowds.
- Reactions: look at player, step aside, flee from danger, phone camera, call police (rare).
- Animation LOD: full body < 40 m, simplified < 100 m, point/impostor beyond.

### 4. Crowd density control

- Target visible pedestrians: 40–80 in a busy district, 10–20 in industrial areas. The current
  slice uses a flat 32-active local target drawn from a 160-walker pool.
- Spawn/despawn off-camera; keep a pool of reusable agents. Hidden walkers recycle onto sidewalk
  nodes 90–112 m from the player, inside the 220 m draw edge.
- Reduce simulation level with distance, never with a visible pop. The current 115/165/220 m
  rings implement this as simulate, sleep, and hide tiers.

### 5. Police

Police are a separate director, not ambient traffic. The 0.3 slice implements the first pass:

- Heat per district drives the response tier: patrol alert, wanted, or lockdown.
- Six foot officers walk the shared sidewalk graph, investigate the nearest node to a crime,
  search for 7 s, and return to their home corner. They use the same CC0 Tevy walker body and
  skeleton as the player and crowd, with patrol, traffic (hi-vis with reflective bands), and
  sergeant (white shirt, gold trim) livery textures derived from the crowd atlas by
  `tools/generate_police_textures.py`; every officer carries a badge, radio, bodycam, duty belt,
  holster, and readable `POLICE` tabs.
- Wanted adds one `PoliceCruiser` that follows the same lane graph but ignores signals and scores
  turns toward the player. Lockdown adds a second pursuit car and one parked roadblock across the
  approach lane. Officers still fight on foot; cars provide pursuit pressure and a physical block.
- Escape: heat decays after 8 s of quiet, and the safehouse or a respawn clears it.
- Arrest and PIT pressure: a wanted or lockdown cruiser behind the suspect car can PIT it on the
  rear quarter (6 s cooldown), and a wanted suspect on foot who stays unarmed and nearly stationary
  near an officer is arrested (fine, safehouse return, BUSTED overlay). See
  [police-heat.md](police-heat.md#pit-manoeuvres).
- Persistence: district heat and the crime, arrest, and PIT counters save in the `police` block and
  reload as a fresh response from the hottest district. Tactical squads remain future work.

See [police-heat.md](police-heat.md) for the implemented model and the GDD for the full wanted
system.

## Performance budgets

| System | Budget (CPU) |
| --- | --- |
| Traffic steering (48 cars) | 1.2 ms |
| Pedestrian navigation (32 active, 160 pooled) | 1.5 ms |
| Lane graph queries | 0.3 ms |
| Police director | 0.5 ms |
| **Total AI** | **≤ 3.5 ms/frame** |

Walkers beyond 165 m are dormant and cost effectively nothing, and walkers beyond 220 m are not
drawn; mid-distance walkers keep drawn poses but skip physics and perception. The local working
set is capped at 32 active walkers.

## Testing

- **Lane graph validation:** every lane reachable, no orphan nodes, turns legal.
- **Gridlock test:** 200 agents for 10 simulated minutes; no permanent deadlock.
- **Player obstruction:** ✅ implemented for a stationary car-sized block with one clear side;
  traffic shifts around it instead of queueing forever.
- **Pedestrian crossing:** agents wait for lights and yield to emergency vehicles.
- **Perf test:** 60 agents in view at 60 FPS on target hardware.
- **Determinism:** same seed and inputs produce the same traffic flow for replay tests.

## Migration plan from the slice

1. Keep the current road-centre graph and reservations as the fallback mode.
2. Promote them into a `LaneGraph` resource with explicit lane nodes and turn permissions.
3. Replace the per-car random turn roll with destination-driven routing.
4. Add traffic lights on intersection nodes and let reservations honor them.
5. Add same-lane following, overtaking, and merge behavior.
6. Promote the block-corner sidewalk graph into an authored nav mesh with schedules and signals.
7. Profile, then raise agent counts.

Each step ships behind a `traffic_mode` feature flag so the slice remains playable.
