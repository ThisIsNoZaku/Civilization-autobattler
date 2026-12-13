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
`-- combat_tests` (or `content_tests`, `run_flow_tests`, `ui_tests`,
`presentation_tests`, `component_tests`).

## Play

1. Choose Sparta, Rome, Persia, Song Dynasty China, the Byzantine
   Empire, or Phoenician Carthage, and begin a new run, or resume a local save.
   The seed is randomized by default; regenerate it or enter an integer to
   reproduce a run.
2. Resolve four events per era. Each choice shows the particular card, upgrade,
   or replacement it will apply. New cards enter unlimited reserve.
3. Before each conflict, drag cards between reserve and board slots (or select a
   card and use the inspector actions) to arrange the active board. The board previews the resulting government before confirmation. Capacity is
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
and Modern, plus 48 civilization-exclusive cards (132 total). `data/civilizations.json`
defines six paired-specialty civilizations, each with two unique cards per era.
Specialty cards are weighted modestly higher in starting selections and event
rewards; cards exclusive to other civilizations are not in the active card pool.
`data/events.json` supplies eight reusable event templates.
`data/governments.json` defines political requirements and abilities.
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
- `src/ui/`: presentation layer, components, navigation, and screens (below).
- `tests/`: content, combat, run/persistence, presentation, component, and
  end-to-end UI regression suites.

### UI architecture

The UI only reads domain state and sends intents to `RunController`; it never
mutates domain objects directly.

- `src/ui/presentation/`: `UiPalette`, the theme builder, `UiGlossary`
  (player-facing names and icons), `UiFormatters`, `UiLayout` breakpoints
  (wide ≥1440, compact ≥1024, tablet ≥768, narrow), and immutable view models
  built by `ViewModelFactory`.
- `src/ui/components/` + `scenes/components/`: reusable controls (card view,
  card slot, life bar, resource counter, dimension/government panels, inspector,
  era header, event choice, confirm dialog). Each exposes `bind(model)` and emits
  intent signals.
- `src/ui/controllers/navigation_controller.gd`: maps run phases to screens.
- `src/ui/screens/` + `scenes/screens/`: menu, draft, board, combat, results.
- `scenes/main.tscn`: app root with safe area, screen host, toast/dialog
  overlays, and UI scaling (Interface scale 85–150%).

The base resolution is 1920×1080 with `canvas_items` stretch and `expand`
aspect. After editing `ui_theme_builder.gd`, regenerate the theme:

```sh
godot --headless --path . --script res://tools/build_theme.gd
```

### Placeholder art and fonts

Every icon and illustration in `assets/ui/icons/` and `assets/ui/placeholders/`
is generated placeholder art with a visible **PLACEHOLDER** watermark. Replace
it with final art before release. Regenerate with
`python3 tools/generate_placeholder_art.py`.

Fonts in `assets/ui/fonts/` are Cinzel and Source Sans 3, used under the SIL
Open Font License (licence files sit alongside the fonts).

JSON dimensions use stable IDs in canonical order:
`military`, `economic`, `diplomatic`, `cultural`. Cards use stable IDs such as
`classical.legion`; each owned copy gets a separate integer instance ID.
Categories are `territory`, `technology`, `value`, `institution`, and `ally`.
Political trait vocabulary is `republican`, `militarist`, `commercial`,
`monarchical`, `religious`, `confederal`, `centralized`, `aristocratic`, `popular`,
and `scholarly`. Gameplay tags describe groups such as `army`, `trade`,
`religious`, `technology`, `coercion`, `raid`, `war`, and `deterrence`; the
catalog's `TAGS` constant is the complete allowed vocabulary.

## Publish to itch.io

`.github/workflows/publish-itch.yml` tests and exports the game on every push to
`master`, then publishes the web build to
https://thisisnozaku.itch.io/civilization-autobattler using the
`thisisnozaku/civilization-autobattler:html5` Butler channel. It can also be run
manually from **Actions**, selecting `master`; other branches cannot publish.

One-time setup:

1. Add a repository **Actions secret** named `BUTLER_API_KEY` containing an
   itch.io API key authorized to upload to this project. Never commit the key.
2. In the itch.io project's edit page, select **HTML** as the project kind and,
   after the first upload, mark the HTML5 upload **This file will be played in
   the browser**. Save the page and choose the desired visibility.

The workflow pins Godot 4.4.1, its matching export templates, and Butler, and
verifies download checksums. When updating these versions, update their
checksums too. The non-threaded `Web` preset avoids requiring cross-origin
isolation headers in an itch.io iframe and explicitly includes JSON content.
Build output is ignored by Git. To export locally after installing Godot's
matching export templates:

```sh
mkdir -p build/web
godot --headless --path . --editor --import --quit
godot --headless --path . --export-release Web build/web/index.html
python3 -m http.server 8000 --directory build/web
```

Open `http://localhost:8000` in a WebGL 2-capable browser; don't open the HTML
directly as a file. Publishing requires the secret and access to the itch.io
project; a local export does not.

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