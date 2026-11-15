# AI and Traffic

**Status:** Active for the slice; target design is proposed
**Last updated:** 2026-11-15

## Current implementation (0.1 + post-release polish)

### Traffic cars

- Spawned by `CityGenerator` on the correct right-hand lane, offset 3 m from the road centre.
- Each has a direction (`+X`, `−X`, `+Z`, `−Z`), a cruise speed (9–13 m/s), and a lane offset.
- Moves with `move_and_slide()` on collision layer 8, masking world, player, drivable cars, and
  other traffic.
- Wraps to the opposite edge at ±140 m.
- Solid against the player, drivable cars, and other traffic.
- Vertical (north–south) traffic yields before a crossing while horizontal traffic is inside or
  approaching. The rule is asymmetric by design, so cross traffic cannot deadlock.
- A 9 m forward `RayCast3D` brakes for obstacles, including the player, drivable cars, and other
  traffic; the red tail lamps brighten while braking.
- Visual: layered chassis, hood, trunk, roof, bumpers, skirts, wheels, emissive head and tail
  lamps, and one unshadowed spot beam per car.

**Purpose:** make the streets read as alive and physical with zero gridlock risk.

**Known limitations:**

- No turning at intersections; cars drive straight through and wrap.
- The yield rule is a placeholder for lights and a real lane graph.
- No sounds or reactions.

### Pedestrians

- `Node3D` walkers on a 19 m square loop around a block.
- Speed 1.2–1.8 m/s, face their movement direction.
- No collision, animation, or reactions.
- Fourteen instances across the slice.

**Purpose:** establish scale and population; provide silhouette variety on sidewalks.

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

- Target visible pedestrians: 40–80 in a busy district, 10–20 in industrial areas.
- Spawn/despawn off-camera; keep a pool of reusable agents.
- Reduce simulation level with distance, never with a visible pop.

### 5. Police (post-slice)

Police are a separate director, not ambient traffic:

- Heat per district drives patrol density and response tier.
- Pursuit: roadblocks, ramming, foot chase, search cones.
- Escape: line-of-sight break, vehicle change, safehouse.
- De-escalation over time when unseen.

See the GDD for the wanted-system design intent.

## Performance budgets

| System | Budget (CPU) |
| --- | --- |
| Traffic steering (30 active) | 1.2 ms |
| Pedestrian navigation (60 active) | 1.5 ms |
| Lane graph queries | 0.3 ms |
| Police director | 0.5 ms |
| **Total AI** | **≤ 3.5 ms/frame** |

Agents beyond 150 m cost < 0.05 ms each via statistical simulation.

## Testing

- **Lane graph validation:** every lane reachable, no orphan nodes, turns legal.
- **Gridlock test:** 200 agents for 10 simulated minutes; no permanent deadlock.
- **Player obstruction:** traffic stops and eventually routes around a parked player car.
- **Pedestrian crossing:** agents wait for lights and yield to emergency vehicles.
- **Perf test:** 60 agents in view at 60 FPS on target hardware.
- **Determinism:** same seed and inputs produce the same traffic flow for replay tests.

## Migration plan from the slice

1. Keep `traffic_car.gd` as a visual-only fallback.
2. Add `LaneGraph` resource and a debug renderer.
3. Replace straight-line motion with lane following, one axis at a time.
4. Add intersection turns and lights.
5. Add collision layers and avoidance.
6. Replace pedestrian loops with sidewalk graph navigation.
7. Profile, then raise agent counts.

Each step ships behind a `traffic_mode` feature flag so the slice remains playable.
