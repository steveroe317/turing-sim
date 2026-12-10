# TuringSim

TuringSim is an iPhone, iPad and Mac app for visualizing and exploring
**Turing patterns**: the spots, stripes, and coral-like branching that
emerge from a Gray-Scott reaction-diffusion system. The patterns are named for
Alan Turing, who described this mechanism mathematically in 1952.

The app's purpose is to show how much variety comes from just two
numbers: the **feed rate `f`** and the **kill rate `k`**. Small moves in
`(f, k)` turn a field of dividing spots into a labyrinth, a slow wave, or
nothing at all. TuringSim runs the simulation live, so you can change the
parameters and watch the pattern reorganize.

## Features

- **Live simulation** of two chemicals, A and B, diffusing and reacting on a
  201 × 201 grid that wraps at the edges, so there are no boundary effects.
- **Thirteen named presets**, from the brain-like *Cerebellum* to *Mitosis*
  and *Waves*. Each is a point in `(f, k)` space chosen for a distinctive
  pattern.
- **Parameter explorer** with an interactive map of `(f, k)` space and fine
  controls for both parameters, for finding patterns between the presets.
- **Start, Pause, Reset and Seed.** Reset returns to a single central patch.
  Seed scatters new patches, so you can see how a pattern responds to a
  disturbance.
- **Generation counter and rate**, to show how far a pattern has evolved.

## The two parameters

The simulation follows two chemicals:

- **A** is fed into every cell at rate `f`, topping it up towards full
  concentration.
- **B** is removed at rate `f + k`, and is made from A by the reaction
  `A + 2B → 3B`.

B spreads half as fast as A. The balance between feeding A and draining B
decides whether B dies out, fills the field, or settles into a stable
structure. That structure depends sensitively on `f` and `k`. The default
point, *Cerebellum* (`f = 0.055, k = 0.062`), grows a brain-like structure.
The other presets, mostly at lower `f`, give dividing spots, lace, tiles and
moving waves.

| Preset | f | k |
|--------|------:|------:|
| Cerebellum | 0.055 | 0.062 |
| Lace | 0.042 | 0.059 |
| Tiles | 0.038 | 0.061 |
| Strings | 0.034 | 0.061 |
| Mitosis | 0.034 | 0.063 |
| Mandala | 0.026 | 0.052 |
| Evolution | 0.026 | 0.056 |
| Shimmer | 0.022 | 0.050 |
| Tunnel | 0.022 | 0.048 |
| Reflections | 0.016 | 0.048 |
| Fog | 0.014 | 0.040 |
| Waves | 0.014 | 0.050 |
| Wavelets | 0.014 | 0.053 |

[docs/architecture.md](docs/architecture.md) covers the update equations,
colour mapping and app structure in detail.

## Requirements

- iOS, iPadOS or macOS 26.1 or later
- A current Xcode to build (the project uses Xcode 27.2's recommended
  settings)

## Building and running

Open `TuringSim.xcodeproj` in Xcode, then pick a scheme and a destination
(iPhone, iPad or My Mac):

| Scheme | Use |
|--------|-----|
| `TuringSim-Development` | Day-to-day work: app, unit tests and UI tests |
| `TuringSim-Production` | Archiving for distribution |
| `TuringTool` | The command-line tool (macOS) |

The app is a single multiplatform target. Build settings live in
`Configurations/*.xcconfig`.

To run the unit tests from the command line:

```sh
xcodebuild -project TuringSim.xcodeproj -scheme TuringSim-Development \
    -destination 'platform=macOS' -only-testing:TuringSimTests test
```

## TuringTool

`TuringTool` is a macOS command-line companion that runs the same simulation
engine without the UI. It exports patterns as **SVG path geometry**, with no
embedded raster, so the output can be used as vector artwork such as icon
layers. It can:

- run any preset, or any `(f, k)` you choose, on a refined grid for smoother
  curves;
- start from a single central seed, as the app does after Reset, or from
  random patches;
- export a series of snapshots across generations, or sweep the contour
  threshold;
- crop to a window, and keep each file under a byte budget with
  `--max-bytes`;
- read options from files with `--options-file`.

Build and run it with the scripts in `scripts/`:

```sh
scripts/build-turing-tool
scripts/run-turing-tool list-presets
mkdir -p tmp
scripts/run-turing-tool export --preset Cerebellum --refine 1 --export-dir tmp
scripts/run-turing-tool --options-file icon-dev/app-icon.opts
```

[`icon-dev/`](icon-dev) holds the app icon's options file (`app-icon.opts`),
options files for icon experiments, and `sweep-generation.opts` and
`sweep-threshold.opts`, which export a pattern across generations or contour
thresholds. [docs/svg-export.md](docs/svg-export.md) is the full guide to the
options and the reasoning behind their defaults.

TuringTool depends on Apple's
[swift-argument-parser](https://github.com/apple/swift-argument-parser), which
Xcode fetches through Swift Package Manager. The app has no third-party
dependencies.

## App icon

The app icon is a pattern from a simulation run: *Cerebellum*, grown from a
single central seed for 4,200 generations. TuringTool exports it as one SVG
path, which is the only layer of an icon built in Apple's **Icon Composer**
(`App/AppIcon.icon`). Icon Composer supplies the rest:

- the background, a gradient rather than an imported image;
- the pattern's colour in each appearance: rust on pale aqua by default,
  lighter orange on dark teal in dark mode, and white for the clear and tinted
  styles;
- the Liquid Glass highlights, translucency and shadow.

The pattern layer uses solid fills set in Icon Composer, so the colours in the
exported SVG don't affect the icon. The colours follow the simulation's own
orange-on-aqua palette, softened so the two don't shimmer where they meet.
[icon-dev/icon-design-notes.md](icon-dev/icon-design-notes.md) explains the
choices, and [icon-dev/README.md](icon-dev/README.md) explains how to regenerate
the icon. TuringTool's `--layers`, `--crop-side` and `--max-bytes` options were
added for this work.

## Project layout

```
App/              App entry point, ContentView, asset catalog, app icon
Core/             Simulation engine, model, and the SVG export pipeline
Data/             Preset labels for the parameter map
Views/            Controls, information display, preset picker, explorer
SimViews/         Rendering back ends (tiles and Metal shaders)
Shaders/          Metal shader source
TuringTool/       Command-line tool
TuringSimTests/   Unit tests (Swift Testing)
TuringSimUITests/ UI tests
Configurations/   .xcconfig build settings
Packages/         Local Swift package (SharedAssets: picker colours)
scripts/          Build and run scripts for TuringTool
icon-dev/         App icon working copy, design notes and TuringTool options files
docs/             Architecture, SVG export guide and code reviews
```

## License

TuringSim is released under the MIT License. See [LICENSE](LICENSE).
