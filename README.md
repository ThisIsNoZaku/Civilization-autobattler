# Age of Rivals — local Godot proof of concept

A text-and-card civilization autobattler for **Godot 4.4+**, written in typed
GDScript. No plugins, external packages, paid assets, servers, or accounts.

## Run

Import `project.godot` in Godot and press **F6** on `scenes/main.tscn`, or press
**F5** to run the project. From the repository directory:

```sh
godot --editor --path .
godot --path .
```

For headless validation, first import the project to register script classes:

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . --script res://tests/run_tests.gd
```

Use your installation's `godot4` executable instead if necessary. Tests use
separate `user://tests/` save paths. To run a targeted suite, append
`-- combat_tests` (or `content_tests`, `run_flow_tests`, `ui_tests`).

## Play

1. Enter an integer seed and begin, or resume a local save.
2. Resolve four events per era. Each choice shows the particular card, upgrade,
   or replacement it will apply. New cards enter unlimited reserve.
3. Before each conflict, toggle active cards and use the arrows to reorder them.
   The board previews the resulting government before confirmation. Capacity is
   8 in Classical/Medieval, 10 in Renaissance, and 12 in Modern. Up to two copies
   of a definition can be active; duplicate instances and earlier-era cards are
   otherwise allowed.
4. Take or skip the optional specialized conflict, then face the mandatory
   same-era ghost. Combat is automatic; watch at 1×/2×/4× or skip playback.
5. Continue even after a loss. Finish all four eras to see the record and history.
   Three mandatory era-clash wins are success; four are perfect. Optional
   conflicts do not inflate the era record.

| Dimension | Spendable resource | Life |
| --- | --- | --- |
| Military | Command | Sovereignty |
| Economic | Wealth | Prosperity |
| Diplomatic | Influence | Legitimacy |
| Cultural | Inspiration | Identity |

These are **eight independent pools**, not interchangeable labels. Spending a
resource does not damage life. Every conflict starts fresh with 100 life and
10 resources per dimension, before explicit snapshot modifiers. Resources
regenerate at 1/second, cap at 100, and never regenerate below 0.25/second after
pressure penalties. There is no passive life healing.

Standard clashes last at most 90 seconds and end when any life bar reaches
zero. Timeouts compare the minimum remaining life fraction, then the total;
exact ties draw. Specialized objectives use their own declared completion
criteria. Combat is computed immediately at 10 integer ticks/second, then
replayed from checkpoints; playback speed never changes the outcome.

### Synergies

Threat is a Military **status**, not another resource or life bar. It caps at
20 and decays once per five seconds; coercive abilities can spend it.
Devastation, Dependency, Isolation, and Unrest cap at 10 and decay once per ten
seconds. Their respective penalties affect Wealth generation, Wealth costs,
ally output, and Command generation by 3% per stack, capped at 30%.

Allies start at loyalty 3 (range 0–5) and pay Influence upkeep every ten
seconds. Failure loses one loyalty; zero disables their abilities until
restored. Loyalty 5 increases scalable output by 25%; loyalty 1–2 reduces it by
25%. Card upgrades stop at level 3 and add 25% per level only to explicitly
`scalable` effects, rounded down.

Political traits come from active cards. Eligible governments are ranked by
weighted score, priority, then ID; an eligible incumbent remains unless a
challenger exceeds its score by two. Governments resolve before combat, never
during it. Their abilities use the same interpreter as cards.

## Content and architecture

`data/cards/` contains 48 Classical cards and 12 each for Medieval, Renaissance,
and Modern (84 total). `data/events.json` supplies eight reusable event
templates. `data/governments.json` defines political requirements and abilities.
`data/ghosts/` supplies at least four distinct opponents per era.
The source design's 32 archetypes remain a future content roadmap, not a set of
hard-coded classes.

- `src/domain/`: versioned run, civilization, card-instance, dimension, and ghost
  data; definitions and instances remain separate.
- `src/content/`: JSON loading and closed-schema validation. Content never
  contains executable expressions.
- `src/sim/`: deterministic `RefCounted` simulation; no scene, rendering, UI
  signal, wall-clock, or Node-timer dependencies. `CombatEngine.simulate()`
  returns structured events, initial/final state, objectives, seed/content
  version, and checkpoints. `initialize()`, `step()`, and `result()` support
  fixed-step tests.
- `src/run/`: seeded event selection, board commands, encounter sequencing,
  government recomputation, and four-era progression.
- `src/persistence/`: safe-boundary JSON saves and replaceable ghost repository.
  A future remote repository must return detached validated snapshots without
  changing simulation rules.
- `src/ui/` and `scenes/`: Control-based screens and reusable card, choice, and
  dimension panels.
- `tests/`: content, combat, run/persistence, and UI-command regression suites.

JSON dimensions use stable IDs in canonical order:
`military`, `economic`, `diplomatic`, `cultural`. Cards use stable IDs such as
`classical.legion`; each owned copy gets a separate integer instance ID.
Categories are `territory`, `technology`, `value`, `institution`, and `ally`.
Political trait vocabulary is `republican`, `militarist`, `commercial`,
`monarchical`, `religious`, `confederal`, `centralized`, `aristocratic`, `popular`,
and `scholarly`. Gameplay tags describe groups such as `army`, `trade`,
`religious`, `technology`, `coercion`, `raid`, `war`, and `deterrence`; the
catalog's `TAGS` constant is the complete allowed vocabulary.

## Persistence and limitations

Saves and player-generated ghosts live under Godot's **user data directory**
(`user://`), not inside the project. Resume is restricted to compatible
schema/content versions and validated content IDs. RNG state is serialized as
text to preserve 64-bit precision in JSON. No partially resolved combat is
saved. Combat effects never permanently destroy owned cards.

This is a balancing PoC: all numbers and specialized objective thresholds are
provisional. There is no networking, matchmaking, 3D, positional combat,
summoning, monetization, or persistent combat-power progression. Optional legacy
selection and adjacency are deferred.

Design source:
https://docs.google.com/document/d/1lK_5AxY-cUhlhF2F3xWlOMI__0aqvBCpShD3mNtHEEw/edit

The linked document was not accessible from the implementation environment;
the supplied version-0.1 specification was used. Reconcile conceptual changes
against that source before expanding the design.