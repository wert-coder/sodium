# Vision — Nightfall City

**Status:** Active
**Owner:** Project lead
**Last updated:** 2026-11-14

## Logline

> A broke nobody arrives in a corrupt harbour city at dusk. By dawn, they can own a block — or be
> buried under one.

## High concept

Nightfall City is a third-person open-world crime sandbox with a first-person pistol view. The
player walks, drives, and takes jobs in a dense modern city ruled by money, favours, and quiet
violence. The game is built around
the fantasy of **climbing from nobody to somebody** using whatever the city gives you: a beat-up
sedan, a phone full of contacts, and the ability to improvise.

The tone is neon-noir, not parody. Rain-slick streets, sodium streetlights, late-night radio,
conversations that never quite say what they mean. Crime is glamorous from a distance and grimy
up close.

## Player fantasy

- **"I can go anywhere and do anything that makes sense here."** No invisible walls in the
  middle of the city, no quest gates on basic movement.
- **"This city is alive even when I am not the main character."** Traffic jams, pedestrians with
  places to be, shops closing, cops changing shifts.
- **"I solved that my way."** Missions define a goal and a few constraints, not a single scripted
  path. The player chooses the vehicle, the entrance, the escape.
- **"I started with nothing and I can see what I built."** Safehouses, cars, contacts, and
  reputation visibly accumulate.

## Design pillars

The full pillar document is [pillars.md](pillars.md). In short:

1. **A city with a pulse** — the world is legible and alive.
2. **Crime is a toolkit** — systems combine; missions are situations, not cutscenes.
3. **Every trip is a story** — traversal and emergent moments matter as much as missions.
4. **Earn the view** — progression is visible, grounded, and paced.

## Target audience

| Segment | Description | Why they care |
| --- | --- | --- |
| Core | 18–40, plays open-world action games, 5–20 h/month | Freedom, systemic moments, a city to learn |
| Adjacent | Narrative-driven players who like crime fiction | Tone, characters, missions with moral texture |
| Curious | Streamers and sandbox tinkerers | Emergent clips, driving, "what happens if…" |

**Age rating target:** ESRB M / PEGI 18 (crime, violence, language). No sexual content. The slice
contains no violence or mature content yet.

**Session length:** 20–90 minutes. Missions are 5–15 minutes; free roam is the connective tissue.

## References and differentiation

| Reference | What we take | What we do not take |
| --- | --- | --- |
| *Grand Theft Auto* series | City structure, mission flow, radio, wanted pressure | Satire-first tone, celebrity-scale scope, online mode |
| *Mafia* series | Cinematic missions, period detail, strong narrative | Linear mission corridors |
| *Sleeping Dogs* | Melee feel, dense Asian city, environmental combat | Full martial-arts focus |
| *Cyberpunk 2077* | Verticality, atmosphere, district identity | RPG stat depth, first-person-only framing |
| *The Getaway* | London streets, in-world UI minimalism | Punishing checkpoints, no HUD at all |

**Our differentiation:** a smaller, denser, **hand-authored-feeling** city at a fixed dusk-to-dawn
time slice, with a mission design philosophy that gives the player a goal and lets the city fight
back. We compete on mood and systemic coherence, not on map size or hours of content.

## Scope reality

A GTA-scale game costs hundreds of millions of dollars and hundreds of people. This project is
explicitly **not** attempting that. The production strategy is:

1. **Vertical slice** (now): one small greybox city, one mission, walking/driving/saving.
2. **Core sandbox** (next): combat, police, shops, three mission types, a real district.
3. **Content build**: more districts, missions, vehicles, audio, story.
4. **Polish and release**: performance, accessibility, platform certification.

Each phase has a hard exit criterion. We do not start the next phase until the current one is
playable, documented, and fun enough to show.

## Success criteria

### For the vertical slice (Milestone 0.1)

- A new player can launch the game without help and understand what to do within 2 minutes.
- Walking, driving, entering/exiting a vehicle, taking a mission, earning money, and saving all
  work in one continuous session.
- The city reads as a place: roads, sidewalks, traffic, pedestrians, dusk lighting, neon.
- 60 FPS at 1080p on the development machine.
- No crash in a 30-minute play session.

### For the full game (north star)

- A reviewer describes the city as "a place I know" after 10 hours.
- Players tell stories about trips that were not missions.
- 8–12 hours of authored story, 20+ hours of systemic play.
- 85+ Metacritic-equivalent reception is *not* the goal; a coherent, finished, distinctive game
  is.

## Non-goals

- Multiplayer, online services, or live-ops.
- A map larger than 4 km².
- Photoreal graphics or licensed vehicles/music.
- A morality meter that judges the player.
- Mobile-first design.
- Content that requires a full-time art team to sustain.

## Elevator pitch (external)

> *Nightfall City* is a single-player crime sandbox set in a rain-soaked harbour metropolis at the
> edge of dawn. You arrive with no money and one contact. Walk, drive, and take work across a
> dense city where every district has its own economy and every job can go loud, quiet, or
> sideways. No chosen one. No superpowers. Just a city that remembers what you did.

## Open questions

1. Does the game need a fixed protagonist, or a silent player character? **Lean:** silent in the
   slice, named protagonist in production.
2. Is the time of day fixed at dusk, or is there a full cycle? **Lean:** fixed dusk for identity;
   a 24-minute cycle unlocks after the slice.
3. How large should the first production district be? **Lean:** 600×600 m, denser than the slice.
4. Do we need a wanted system at all, or can police pressure be mission-specific? **Lean:**
   wanted system in the core sandbox phase; not in 0.1.
