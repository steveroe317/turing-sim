# TuringSim Architecture

## Overview

TuringSim is a real-time interactive simulation of Gray-Scott reaction-diffusion systems, running on iOS, iPadOS, and macOS. It visualises how two chemicals, A and B, spread across a 201×201 toroidal grid and react with each other, producing the organic-looking patterns (spots, stripes, coral-like branching) that Alan Turing first described mathematically in 1952.

The app lets you watch patterns evolve live, tune the two key parameters (`f` and `k`) by hand or by picking from 13 named presets, and explore the parameter space on an interactive map.

A companion macOS command-line tool, **TuringTool**, runs the same engine headlessly and exports patterns as SVG path geometry. Its main use is making the app icon.

---

## Project Structure

```
TuringSim/
├── App/              # App entry point, ContentView, asset catalog, AppIcon.icon
├── Core/             # Simulation engine, model, presets, SVG export pipeline
├── Data/             # TuringMapLabels (preset names for the map)
├── Views/            # All other UI (controls, info, preset picker, explorer)
├── SimViews/         # Three interchangeable rendering backends
├── Shaders/          # Metal shader source
├── Packages/         # Local Swift package: SharedAssets (picker colours)
├── TuringTool/       # Command-line SVG export tool
├── TuringSimTests/   # Unit tests (Swift Testing)
├── TuringSimUITests/ # UI tests (Xcode template only)
├── Configurations/   # .xcconfig build settings (project, per-target)
├── scripts/          # build-turing-tool, run-turing-tool
├── icon-dev/         # App icon working copy, design notes, TuringTool options files
└── docs/             # This file, svg-export.md, code reviews
```

### Targets

| Target | Platform | Description |
|--------|----------|-------------|
| `TuringSim` | iOS / iPadOS / macOS 26.1 | Single multiplatform app target |
| `TuringSimTests` | iOS / iPadOS / macOS | Unit tests for the engine and the SVG export pipeline, hosted in the app |
| `TuringSimUITests` | iOS / iPadOS / macOS | Xcode's template UI tests; no app-specific tests yet |
| `TuringTool` | macOS | Command-line tool: headless simulation and SVG export |

All app sources (`App/`, `Core/`, `Data/`, `Views/`, `SimViews/`, `Shaders/`) compile into the one `TuringSim` target. Small platform differences are handled with conditionals at the modifier or value level (the iOS wheel picker style in `SimSelectPicker`, the window background colour in `ContentView`). Build settings live in `Configurations/*.xcconfig`; platform-specific values use `[sdk=iphone*]` / `[sdk=macosx*]` conditions.

The project uses folder-synchronised groups. `TuringTool/` belongs wholly to the tool. The tool also compiles a subset of `Core/`, plus `Data/TuringMapLabels.swift` and `Views/SimColors.swift`, listed as membership exceptions in `project.pbxproj`. A new Core file the tool needs must be added to that list. See [Code shared with TuringTool](#code-shared-with-turingtool).

### Dependencies

- **swift-argument-parser** (Apple), linked into `TuringTool` only and pinned in `Package.resolved`.
- **SharedAssets** (`Packages/SharedAssets`), a local package providing `Color.pickerBackground`, `.pickerForeground` and `.pickerTint` from its own asset catalog. Used by `SimSelectPicker`.

The app itself uses no third-party code.

### Language settings

The app target builds in Swift 6 language mode with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and approachable concurrency. Any type without an annotation is therefore main-actor isolated in the app. The test and tool targets do not set default isolation.

### Schemes

| Scheme | Contents | Configurations |
|--------|----------|----------------|
| `TuringSim-Development` | App, unit tests, UI tests | Run/Test/Analyze → Debug; Profile/Archive → Release |
| `TuringSim-Production` | App only | Run/Analyze → Debug; Profile/Archive → Release (use for App Store archives) |
| `TuringTool` | CLI tool | Run/Test/Analyze → Debug; Profile/Archive → Release |

All schemes are shared (`TuringSim.xcodeproj/xcshareddata/xcschemes`). Pick the destination (iPhone, iPad, or My Mac) to choose the platform. `scripts/build-turing-tool` builds the tool in Release into `.build/`, and `scripts/run-turing-tool` runs that build.

---

## The Simulation: Gray-Scott Reaction-Diffusion

### What it models

A reaction-diffusion system tracks two chemical concentrations across a spatial grid. At each time step, both chemicals spread (diffuse) outward from areas of high concentration and react with each other locally. The interplay of different diffusion rates and reaction strengths can produce a rich variety of stable, self-organising patterns.

In the Gray-Scott model, the two chemicals are:
- **A**, which starts everywhere at full concentration (1.0) and is continuously replenished at the feed rate `f`.
- **B**, which starts near zero, seeded in a small patch at the centre. It is drained at rate `f + k`, and made from A by the reaction `A + 2B → 3B`.

B catalyses the conversion of A into more B, but B also decays at a fixed rate. When these processes balance, a stable spatial pattern emerges.

### The update equations

Every generation, each cell `j` is updated in two stages.

**Stage 1: Diffusion**

The discrete Laplacian is approximated using a 3×3 neighbourhood with toroidal (wrap-around) edges:

| Neighbour type | Weight for A | Weight for B |
|---------------|-------------|-------------|
| Centre (self) | −dA = −1.0 | −dB = −0.5 |
| Orthogonal (4 cells) | 0.2 × dA = 0.2 | 0.2 × dB = 0.1 |
| Diagonal (4 cells) | 0.05 × dA = 0.05 | 0.05 × dB = 0.025 |

These weights sum to zero, which is the defining property of a discrete Laplacian: a uniform field produces zero net flux. The different weights for orthogonal and diagonal neighbours reflect their different distances in the grid.

`SimEngine.applyLaplacian` computes `diffusedA[j]` and `diffusedB[j]` as a *gather*: each cell sums its nine neighbours directly, with row offsets precomputed per row and wrap-around handled at the edges. Earlier versions walked precomputed `DiffusionLink` adjacency lists (a scatter). Because the stencil is symmetric, the two give the same result, and `SimEngineTests.gatherDiffusionMatchesOriginalScatter` checks this. The gather avoids a heap allocation per cell, which matters on TuringTool's refined grids.

**Stage 2: Reaction**

```
a_only_evolve    = A[j] + diffusedA[j] + f × (1 − A[j])
b_only_evolve    = B[j] + diffusedB[j] − (f + k) × B[j]
a_to_b_transfer  = min(r × A[j] × B[j]², a_only_evolve)

A′[j] = a_only_evolve − a_to_b_transfer
B′[j] = max(b_only_evolve + a_to_b_transfer, 0)
```

Term by term:
- `f × (1 − A)`: feed, which replenishes A toward 1.0 at rate `f`
- `−(f + k) × B`: kill, which drains B at combined rate `f + k`
- `r × A × B²`: the autocatalytic reaction. B converts A into more B, but needs two B molecules, so the rate is proportional to B²
- The `min(…, a_only_evolve)` clamp prevents A from going negative
- The `max(…, 0)` clamp prevents B from going negative

### Parameters

| Parameter | Symbol | Fixed/Tunable | Default | Meaning |
|-----------|--------|--------------|---------|---------|
| Diffusion rate of A | `dA` | Fixed | 1.0 | How fast A spreads |
| Diffusion rate of B | `dB` | Fixed | 0.5 | How fast B spreads (always slower than A) |
| Reaction rate | `r` | Fixed | 1.0 | Scale of the A→B conversion |
| Feed rate | `f` | **Tunable** | 0.055 | Rate A is replenished; range 0.0–0.1 |
| Kill rate | `k` | **Tunable** | 0.062 | Rate B is removed; range 0.0–0.1 |

The app rounds `f` and `k` to three decimal places before passing them to the engine. Small changes in `f` and `k` produce qualitatively different patterns: spots, stripes, spirals, or uniform steady states. The parameter space map (see [Parameter Space & Presets](#parameter-space--presets)) shows where interesting patterns live.

`dA`, `dB` and `r` are fixed in the app, but they are `SimEngine` initialiser parameters, and TuringTool scales `r` with `f` and `k` when it refines the grid (see [TuringTool and SVG Export](#turingtool-and-svg-export)).

### Grid and initialisation

- **Grid**: 201×201 cells, stored as flat `[Double]` arrays indexed by `x × 201 + y`
- **Topology**: toroidal. Edges wrap, so there are no boundary artefacts
- **Initial state**: A = 1.0 everywhere; B = 0.0 except an 11×11 patch (`seedRadius` 5) at the centre where B = 1.0
- **Seeding**: `seedRandomly(probability:randomSeed:)` stamps additional B patches at random positions, with a default probability of 0.01% per cell. With a `randomSeed` it uses `SeededGenerator` (SplitMix64), so a run can be repeated; the app passes none and uses the system generator.

### Colour mapping

Each cell's colour is derived from the ratio `level = B / (A + B)`, taken as 1.0 when both are zero. This value in [0, 1] drives three phase-shifted sine waves:

```
redPhase   = level × π
greenPhase = level × π + π/3
bluePhase  = level × π + 2π/3

R = (sin(redPhase)   + 1) / 2
G = (sin(greenPhase) + 1) / 2
B = (sin(bluePhase)  + 1) / 2
```

At `level = 0` (pure A) the colour is pale aqua, about (0.50, 0.93, 0.93). As `level` rises it moves through warm yellow to orange near 0.5, and towards a dark red at 1.0. In practice the two stable states sit near 0.03 and 0.47, so patterns appear as orange-amber structures on pale aqua. The app icon's palette is based on this pair. The formula is repeated in each of the three render views.

---

## Architecture Layers

### Core Layer (`Core/`)

Computation with no UI dependencies, apart from `SimModel` (below).

**`SimEngine`** (`SimEngine.swift`): the Gray-Scott implementation, isolated to `@SimActor`. Owns the `A` and `B` concentration arrays, the diffusion scratch buffers and the generation counter. Entry points:

- `advance(by:)` runs N generations without copying state, for headless runs reported in chunks.
- `evolve(for:) -> SimSnapshot` runs N generations and returns a snapshot.
- `snapshot()` returns the current state without advancing.
- `start()`, `stop()`, `resetGraph()`, `seed(x:y:)` and `seedRandomly(probability:randomSeed:)` control and seed the run.

The initialiser takes the grid size, `f`, `k`, `dA`, `dB`, `r` and seed radius. `init(refinement:)` builds one from a `SimRefinement`.

**`SimActor`** (`SimActor.swift`): a custom `@globalActor` that gives `SimEngine` its own serial executor, independent of the main actor. All mutations to A/B happen here.

**`SimSnapshot`** (`SimSnapshot.swift`): a `nonisolated`, `Sendable` struct carrying `generation`, `cellsPerEdge`, and the `A`/`B` arrays, so it can cross actor boundaries safely.

**`SimPreset`** (`SimPreset.swift`): the canonical table of the 13 named `(f, k)` points, with `named(_:)` (case-insensitive) and `nearest(to:)` lookups. Both the app's map labels and TuringTool's `--preset` option read it.

**`TuringMapPoint`** (`TuringMapPoint.swift`): a `Hashable` `(f, k)` pair with a Euclidean `distance(to:)`, used as the label dictionary key and for nearest-preset lookup.

**`GenerationRateMeter`** (`GenerationRateMeter.swift`): the rolling throughput average behind `SimModel.generationRate`.

**`SimRefinement`** and **`SeededGenerator`**: used by TuringTool; see below.

The remaining Core files form the SVG export pipeline, described under [TuringTool and SVG Export](#turingtool-and-svg-export).

### State / Model Layer (`Core/SimModel.swift`)

**`SimModel`** is an `@Observable` class, main-actor isolated by the app's default isolation, that bridges the simulation engine and the SwiftUI view tree. It owns:

- The live `f` and `k` values (writable from the UI)
- A copy of the latest `A` and `B` arrays and `cellsPerEdge` (read by the rendering views)
- Derived display values: `generation`, `generationRate`
- Private request flags: `startRequested`, `pauseRequested`, `seedRequested`, `resetRequested`

At init, `SimModel` creates a long-running `Task` that creates a `SimEngine`, reads its starting `f` and `k`, then loops until cancelled:

1. If the UI's `f` or `k` differs from the engine's, rounds them to three decimals and pushes them into the engine
2. Handles request flags with the matching engine calls (`start`, `stop`, `seedRandomly`, `resetGraph`)
3. If the engine is paused, sets `generationRate` to 0; unless a seed or reset just happened, sleeps 50 ms and loops
4. Calls `await engine.evolve(for: 50)`, crossing the actor boundary into `@SimActor`
5. Copies the returned `SimSnapshot` into `cellsPerEdge`, `A`, `B` and `generation`, and, if the engine is running, records the frame's time and updates `generationRate`

Handling requests before the pause check means Seed and Reset take effect, and redraw, even while paused.

`generationRate` comes from a `GenerationRateMeter`: a rolling average over the last 10 frames (500 generations), timed with `ContinuousClock` over the call to `evolve`, so it reports engine throughput rather than screen frame rate. A paused engine's `evolve` returns without advancing, so only running frames are recorded, and the rate reads 0 while paused. Recording a paused frame used to make the rate spike after Reset.

The task is cancelled in an `isolated deinit`. Views read state through `cellLevel(w:h:)` (one cell) and `getCellLevels()` (the whole grid as `B / (A + B)`).

### View Layer (`Views/`, `Data/`)

All views read shared state via `@Environment(SimModel.self)` and `@Environment(TuringMapLabels.self)`. `CoreView` owns both and injects them.

| View | Role |
|------|------|
| `CoreView` | Root layout; owns `SimModel` and `TuringMapLabels`; manages overlay visibility |
| `SimInformationView` | Read-only display of f, k, preset name, generation, rate |
| `SimControlView` | Start/Pause, Seed, Reset, Select, Explore buttons |
| `SimSelectView` | Overlay with a picker over the 13 presets |
| `SimSelectPicker` | The picker itself: wheel style on iOS, colours from `SharedAssets` |
| `TuringPointItem` (`SimSelectPickerItem.swift`) | Picker item: an id and a `TuringMapPoint` |
| `SimExploreView` | Overlay parameter explorer with map and steppers/sliders |
| `TuringMapView` | Interactive (f, k) parameter-space image with crosshair |
| `SimParameterView` | Reusable Stepper + Slider for a single parameter in 0.0–0.1, step 0.001 |
| `SimButtonStyle` | Capsule button style used app-wide (`ButtonBackground` colour asset) |
| `SimColors` | Named `Color` extensions; not currently used by any view |
| `TuringMapLabels` (`Data/`) | `@Observable` dictionary from `TuringMapPoint` to preset name, built from `SimPreset.all` |

`SimSelectView` and `SimExploreView` are mutually exclusive overlays in a `ZStack` in `CoreView`, and each disables the other's button. Each works on local `@State` copies of `f` and `k` and writes them into `SimModel` only on Confirm.

`App/ContentView` sets the window background colour (slightly different on macOS and iOS), applies `SimButtonStyle` and hosts `CoreView`. `CoreView`'s title is drawn through a `passthrough` colour effect shader.

### Rendering Layer (`SimViews/`, `Shaders/`)

Three interchangeable `View` structs, all reading from `@Environment(SimModel.self)`:

| `SimViewType` | View struct | Shader | Quality | CPU cost |
|------|-------------|--------|---------|----------|
| `.tile` | `SimTileView` | None | Sharp cells | High |
| `.shader` | `SimShaderView` | `turingdrawblock` | Sharp cells | Low |
| `.smoothShader` | `SimSmoothShaderView` | `turingdrawsmooth` | Smooth interpolation | Low |

`SimViewType` also has a `.none` case. `CoreView` takes two values, `viewTypeA` and `viewTypeB`, so it can show two renderers side by side for comparison. `viewTypeA` always shows a view (`.none` falls back to tiles); `viewTypeB` shows nothing when `.none`. `ContentView` currently passes `viewTypeA: .tile, viewTypeB: .none`.

---

## Data Flow

End-to-end, from engine compute to pixels on screen:

```
[User gesture / button tap]
        │
        ▼
SimModel (main actor)
  sets request flag or updates f/k
        │
        ▼
SimModel Task loop (crosses to @SimActor)
  engine.evolve(for: 50)  →  SimSnapshot
        │
        ▼
SimModel (main actor)
  updates A[], B[], generation, generationRate
  @Observable triggers SwiftUI invalidation
        │
        ▼
SimTileView: simModel.cellLevel(w:h:) per cell → Color
SimShaderView / SimSmoothShaderView: simModel.getCellLevels() → [Color]
        │
        ▼
  ┌──────────────────────────────────┐
  │  TILE: Canvas draws 40,401 rects │
  │  SHADER: .colorArray → GPU       │
  │  SMOOTH_SHADER: .colorArray → GPU│
  └──────────────────────────────────┘
        │
        ▼
      Screen
```

Running 50 generations per frame keeps per-frame overhead low while still showing visible evolution. At typical speeds this gives several thousand generations per second.

---

## Rendering Modes

### Tile (CPU Canvas)

`SimTileView` uses a SwiftUI `Canvas` closure. For every frame, it iterates the full 201×201 grid, maps each cell level to a `Color`, then fills and strokes a rectangle one cell in size. The stroke after the fill is deliberate: without it, a "screen door" pattern of hairline gaps appears between cells on both macOS and iOS. This is the simplest renderer but the most CPU-intensive, with 40,401 fill-and-stroke pairs per frame.

### Block Shader (GPU)

`SimShaderView` converts levels to a `[Color]` array, then passes it to the Metal shader `turingdrawblock` via `.visualEffect { content.colorEffect(…) }`. The shader maps each screen pixel to a grid cell index with integer truncation, so each cell renders as a solid block.

```metal
float2 simCellPoint = (position / size) * simWidth;
int simCellOffset = int(simCellPoint.x) * simWidth + int(simCellPoint.y);
return colors[simCellOffset];
```

### Smooth Shader (GPU with interpolation)

`SimSmoothShaderView` uses the same data pipeline as the block shader but calls `turingdrawsmooth`. For each pixel, the shader:

1. Computes the pixel's position within its cell
2. Identifies the 4 nearest cell centres (current, horizontal, vertical, diagonal), with toroidal wrapping
3. Calculates the Euclidean distance from the pixel to each centre
4. Applies a `smoothstep` falloff over one cell width to produce a weight for each neighbour
5. Blends the four neighbour colours in proportion to their weights

This gives smooth gradients across cell boundaries and a more organic look.

`Shaders/SimView.metal` also defines `passthrough` (used for the title) and `checkerboard` (unused).

---

## Parameter Space & Presets

The `(f, k)` plane has a narrow band of parameter combinations that produce interesting self-sustaining patterns. Outside this band, the system either collapses to A = 1 / B = 0 or grows uncontrolled.

`TuringMapView` renders a precomputed 1500×1500 image of this space (the `turing-space-1500x1500` asset) with a translucent overlay (`TuringMapMask_100x100_v1`, 30% opacity) highlighting stable regions. The coordinate mapping is:

- **X axis** → k: 0.0 (left) to 0.1 (right)
- **Y axis** → f: 0.1 (top) to 0.0 (bottom)

Tap or drag on the map to jump to any `(f, k)` point. The crosshair follows the current selection.

`SimPreset.all` defines 13 named points:

| Name | f | k |
|------|---|---|
| Cerebellum | 0.055 | 0.062 |
| Lace | 0.042 | 0.059 |
| Tiles | 0.038 | 0.061 |
| Strings | 0.034 | 0.061 |
| Mitosis | 0.034 | 0.063 |
| Mandala | 0.026 | 0.052 |
| Shimmer | 0.022 | 0.050 |
| Evolution | 0.026 | 0.056 |
| Tunnel | 0.022 | 0.048 |
| Reflections | 0.016 | 0.048 |
| Fog | 0.014 | 0.040 |
| Waves | 0.014 | 0.050 |
| Wavelets | 0.014 | 0.053 |

`TuringMapLabels` builds its point-to-name dictionary from this table.

`SimInformationView` looks up the current `(f, k)` exactly, so it shows a preset name only when the parameters are exactly on a preset (which the three-decimal rounding makes reliable) and is blank between presets.

`SimSelectView` sorts the presets by descending `(f, k)`, so the order is stable, and opens the picker on the preset nearest the current parameters. A hidden copy of the picker is measured so the loading placeholder takes the same height.

---

## Concurrency Design

```
Main Actor                    @SimActor
──────────────────────        ─────────────────────
SimModel (@Observable)        SimEngine
  f, k, A[], B[]    ◄──────── evolve(for:) → SimSnapshot
  generation                  set_f / set_k
  generationRate              start / stop
  request flags               resetGraph / seedRandomly
  simTask (Task)
```

**Why a custom global actor?** Running the engine on the main actor would block the UI during diffusion. A background `Task` without isolation risks data races. `@SimActor` gives the engine its own serial executor, so all reads and writes to the A/B arrays are safe by construction, and `await engine.evolve(…)` suspends the model's loop until the engine finishes.

**Request flag pattern.** UI callbacks don't call the engine directly, which would need an actor hop from each button. Instead `SimModel` exposes simple methods (`start()`, `pause()`, `reset()`, `seedRandomly()`) that set a flag, and the task loop acts on the flags between frames, on the correct actor.

**`nonisolated` Core types.** Because the app defaults to main-actor isolation, an unannotated struct in `Core/` would be `@MainActor` in the app, and `SimEngine` on `@SimActor` couldn't use it. The value types the engine and export pipeline share (`SimSnapshot`, `SimPreset`, `SimRefinement`, `TuringMapPoint`, `ScalarField`, and so on) are therefore declared `nonisolated`. New Core value types should be too.

---

## Responsive Layout Strategy

The app targets a wide range of screen sizes, from a small iPhone through iPad to Mac, without separate layout files. `ViewThatFits` picks the most compact layout that fits the available space:

| View | Layouts tried |
|------|--------------|
| `SimInformationView` | Single HStack → two-row HStack → VStack |
| `SimControlView` | Single row of five buttons → two rows (3 + 2) |
| `SimParameterView` | HStack → VStack |
| `CoreView` (explorer) | `SimExploreView` at 6 map sizes, 800 → 300 points |
| `CoreView` (controls) | `SimControlView` wrapped in an HStack → VStack |

`SimControlView` measures every button label through `ButtonWidthPreferenceKey` and gives all buttons the widest width, so the control row stays balanced at any locale or Dynamic Type size.

---

## TuringTool and SVG Export

TuringTool (`turingtool`) is an `AsyncParsableCommand` with two subcommands, `export` (the default) and `list-presets`. [svg-export.md](svg-export.md) is the user guide: options, options files, and the reasoning behind each default. This section covers how it is built.

### Entry point and options files

`TuringTool/TuringTool.swift` holds `@main`; the file must not be named `main.swift`, since Swift forbids `@main` there. Its `main()` expands every `--options-file <path>` with `OptionsFile.expand` before ArgumentParser sees the arguments, so options from a file get the same parsing, validation and help as typed ones. `OptionsFile` lives in Core, with no ArgumentParser dependency, so the unit tests can reach it.

### Export run

`ExportCommand.run()`:

1. Resolves the preset (or `--feed`/`--kill`) into a `SimRefinement`.
2. Builds a `SimEngine(refinement:)`, which starts with the centre patch. `--seeding random` (the default) adds `seedRandomly` with a fixed seed (7 unless `--random-seed` is given), so runs are reproducible.
3. Steps the engine with `advance(by:)` in chunks of about 1% for the progress line, up to each generation in the `ExportSchedule`.
4. At each scheduled generation, converts the snapshot to a `ScalarField` once and vectorises it at each threshold of the `ThresholdSweep` (or the single `--threshold`, or Otsu's choice).
5. Writes `<name>-NNNNN[_TTT].svg`, plus `-background` and `-foreground` layer files under `--layers`.

Progress and diagnostics go to stderr through `Log`, so stdout stays clean.

### Refinement

`SimRefinement` runs the simulation on a grid `factor` times finer while keeping the pattern the same size on the canvas. The solver is explicit, so halving the cell spacing and quartering the timestep leaves `dA` and `dB` unchanged, while `f`, `k` and `r` scale by `1 / factor²` and the run needs `factor²` as many generations. Without this, a finer grid gives more, thinner stripes rather than better-resolved ones. The cost is quartic: `--refine 2` (the default) is about 16 times the work of `--refine 1`. Seed radius scales with `factor`, and seeding probability with `1 / factor²`. Export schedules are in *base* generations so they mean the same physical time at any refinement.

### Vectorisation pipeline

All of these are `nonisolated` value types in `Core/`, so a future in-app export could reuse them:

```
SimSnapshot
   │  ScalarField.levels(of:)        B / (A + B) per cell
   ▼
ScalarField ── cropped(to: FieldRegion)   optional --crop / --crop-side
   │  OtsuThreshold.value(for:)       unless --threshold is given
   ▼
IsoContourExtractor.contours          marching squares → [IsoContour]
   │  ContourSimplifier               Ramer-Douglas-Peucker, --tolerance
   ▼
SVGPathBuilder.pathData               Catmull-Rom → cubic Béziers, compact relative path data
   ▼
SVGDocument.render / .layers          SVG wrapper, optional background rect
```

`PatternVectorizer` packages the pipeline as `trace` (crop, threshold, contour) followed by `render` (simplify, write). `SizeLimitedVectorizer` uses the split for `--max-bytes`: it traces once, then bisects the simplification tolerance until the file fits the budget, such as the roughly 5 KB Icon Composer recommends.

A few details worth knowing:

- **Threshold.** The level field doesn't span 0 to 1. At the default parameters the two states sit near 0.03 and 0.47, so a fixed 0.5 selects almost nothing; Otsu's method finds the valley between them.
- **Closed contours.** The extractor treats the field as padded with below-threshold values, so shapes cut by the edge or a crop close along the border instead of across the artwork. Segments are joined by matching integer grid-edge keys, not floating-point coordinates.
- **Border runs.** `FieldPoint.borderEdges(extent:)` identifies points on the field border. The simplifier keeps the points where a contour meets the border, and the path builder writes border runs as straight lines rather than splines.
- **Fill rule.** All rings go into one compound path with `fill-rule="evenodd"`, which handles nested islands without tracking winding direction.

### Code shared with TuringTool

The tool compiles these files from outside `TuringTool/`:

- `Core/`: `SimActor`, `SimEngine`, `SimSnapshot`, `SimPreset`, `SimRefinement`, `SeededGenerator`, `TuringMapPoint`, `ScalarField`, `FieldPoint`, `FieldRegion`, `OtsuThreshold`, `IsoContour`, `IsoContourExtractor`, `ContourSimplifier`, `SVGPathBuilder`, `SVGDocument`, `PatternVectorizer`, `SizeLimitedVectorizer`, `ExportSchedule`, `ThresholdSweep`, `OptionsFile`
- `Data/TuringMapLabels.swift`, `Views/SimColors.swift`

`SimModel` is the only Core file the tool doesn't build.

---

## App Icon

The icon is an Icon Composer document, `App/AppIcon.icon`. Its working copy is in `icon-dev/AppIcon.icon` and is copied by hand into `App/`.

- **Artwork.** A single SVG layer: the *Cerebellum* pattern after 4,200 generations from a central seed, exported by TuringTool with `icon-dev/app-icon.opts` (`--refine 2`, `--threshold 0.3`, `--decimals 0`, `--max-bytes 5000`). It is one even-odd path on a 1024×1024 canvas.
- **Background.** Not an imported layer. The icon's own fill is a linear gradient, with separate default and dark variants.
- **Colours.** The pattern layer uses solid fills set in Icon Composer, one each for default, dark and tinted, so the colour baked into the SVG is ignored. Replacing the SVG with a new export therefore keeps the colours.
- **Glass.** Glass is off on the layer itself. Highlights, translucency (0.3) and a neutral shadow are set on the group, with specular highlights inside by default and outside in dark mode.

`icon.json` holds the exact values. [icon-dev/icon-design-notes.md](../icon-dev/icon-design-notes.md) records the reasoning, from Apple's guidance to the softened background that stops the rust and aqua from shimmering. [icon-dev/README.md](../icon-dev/README.md) covers regenerating the artwork.

---

## Testing

`TuringSimTests` uses Swift Testing and is hosted in the app (`@testable import TuringSim`). Run it with the `TuringSim-Development` scheme or the `xcodebuild` command in the README.

| Suite | Covers |
|-------|--------|
| `SimEngineTests` | Seeded reproducibility, initial state, gather diffusion against the original `DiffusionLink` scatter |
| `SimRefinementTests` | Grid, timestep and parameter scaling |
| `GenerationRateMeterTests` | Rolling rate average; frames that advance nothing are ignored |
| `OtsuThresholdTests`, `IsoContourExtractorTests`, `ContourSimplifierTests` | Threshold choice, contour tracing and decimation |
| `SVGPathBuilderTests`, `SVGDocumentTests` | Path encoding (checked by parsing it back with `PathDataParser`) and document output |
| `SizeLimitedVectorizerTests` | Fitting files to a byte budget |
| `FieldRegionTests`, `ExportScheduleTests`, `ThresholdSweepTests` | Cropping, export series and sweep naming |
| `OptionsFileTests` | Options-file tokenising, quoting, includes and cycle detection |

`FieldTestSupport.swift` and `PathDataParser.swift` are test helpers. `TuringSimTests.swift` and the `TuringSimUITests` target are still Xcode's empty templates; the views have no tests.

---

## Key Files Quick Reference

| File | What to read it for |
|------|-------------------|
| `Core/SimEngine.swift` | The Gray-Scott update loop; gather Laplacian; seeding |
| `Core/SimModel.swift` | The simulation task loop; parameter change detection; request flag pattern |
| `Core/SimSnapshot.swift` | Cross-actor data transfer contract |
| `Core/SimActor.swift` | The engine's global actor |
| `Core/SimPreset.swift` | All 13 preset (f, k) values and names |
| `Core/SimRefinement.swift` | Grid and timestep scaling for refined runs |
| `Core/PatternVectorizer.swift` | The SVG export pipeline end to end |
| `Data/TuringMapLabels.swift` | Preset names keyed by map point |
| `SimViews/SimTileView.swift` | CPU Canvas renderer; colour-mapping formula |
| `SimViews/SimShaderView.swift` | How levels become a Metal colour array |
| `SimViews/SimSmoothShaderView.swift` | Same as above but with the smooth shader |
| `Shaders/SimView.metal` | `turingdrawblock` and `turingdrawsmooth` implementations |
| `Views/CoreView.swift` | Root layout; environment injection; overlay management |
| `Views/TuringMapView.swift` | Canvas-to-(f, k) coordinate mapping; gesture handling |
| `Views/SimExploreView.swift` | Local state pattern for parameter exploration |
| `Views/SimSelectView.swift` | Nearest-preset initialisation; picker sizing |
| `App/ContentView.swift` | App root view; render mode selection |
| `TuringTool/TuringTool.swift` | CLI entry point; options-file expansion |
| `TuringTool/ExportCommand.swift` | Export options, validation and the run loop |
| `App/AppIcon.icon/icon.json` | App icon layers, colours and glass settings |

---

## Unused / Future Work

**`SimModel.getAFloats()` / `getBFloats()`**: Accelerate double-to-float conversions of the raw A and B arrays. No view uses them; the shader views use the derived level and colour arrays. They would suit a future renderer that needs the concentrations themselves.

**Dual-view comparison mode**: `CoreView` can render two simulation views side by side, but `ContentView` passes `viewTypeB: .none`. The slot could compare render modes or, with a second engine, different parameter sets.

**In-app export**: the vectorisation pipeline is in Core and free of UI and ArgumentParser dependencies, so the app could offer SVG export without moving code.

**Leftovers**: `SimColors`, the `checkerboard` shader, the `TuringMap_100x100_v1` image asset and `ScalarField.inhibitor(of:)` are not used anywhere.
