# SVG Export

TuringTool turns a simulation snapshot into SVG path geometry — real Bézier
curves, no embedded raster — suitable for use as an Icon Composer layer.

## Setup

The tool depends on [swift-argument-parser], already referenced in
`project.pbxproj` with the rule **Up to Next Major Version** from `1.5.0` and
linked into the **TuringTool** target only. The resolved version is pinned in
`TuringSim.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

`TuringTool/main.swift` has been removed. Swift forbids `@main` in a file with
that name, so the entry point is now `TuringTool/TuringTool.swift`.

[swift-argument-parser]: https://github.com/apple/swift-argument-parser

## Usage

```
turingtool list-presets
turingtool export --preset Cerebellum --refine 2                 # writes ./maze-06000.svg
turingtool export --generations 12000 --export-step 1000 --export-dir frames
```

### Options that matter

| Option | Default | Notes |
|--------|---------|-------|
| `--preset` | Cerebellum | Any name from `list-presets` |
| `--feed`, `--kill` | from preset | Override `f` and `k` directly |
| `--refine` | 2 | Grid refinement factor. **Quartic cost.** |
| `--generations` | 6000 | Before refinement; scaled by `refine²` |
| `--seeding` | random | `center` starts from one central patch, as the app does after Reset; `random` adds scattered patches, as after Reset then Seed |
| `--random-seed` | 7 | Makes a `--seeding random` run reproducible; rejected with `--seeding center` |
| `--threshold` | Otsu | Isoline level; the first level of a sweep |
| `--threshold-step` | none | Starts a sweep; at least 0.001 |
| `--threshold-limit` | none | Last sweep level, inclusive if a step lands on it; below 1 |
| `--tolerance` | 0.2 | Decimation, in grid cells; the starting point under `--max-bytes` |
| `--max-bytes` | none | Largest size per file; raises the tolerance until each file fits. At least 200 |
| `--decimals` | 2 | Decimal places in path data. Use 0 for icons |
| `--crop-side` | none | Centred square window, in cells |
| `--canvas` | 1024 | Output size in points |
| `--export-dir` | `.` | Must already exist |
| `--name` | maze | Files are `<name>-NNNNN.svg` |
| `--export-step` | `--generations` | Base generations between exports |
| `--export-start` | `--export-step` | First base generation exported; 0 exports the seed state |
| `--layers` | off | Also write `-background` / `-foreground` files. With `--background none` only the foreground is written |
| `--options-file` | none | Read options from a file, spliced in where it appears; repeatable |

Build the tool in Release (`xcodebuild -scheme TuringTool -configuration
Release`, or Product → Build For → Profiling) before a refined run. `--refine 2`
is about 3.9 × 10⁹ cell updates, which takes minutes at `-Onone`. The tool logs
the cell-update count before it starts.

### Options files

`--options-file <path>` (or `--options-file=<path>`) is replaced by the options
in the file before parsing, so a long run can be kept and reused:

```
# Icon Composer layer for the Cerebellum icon
export
--preset Cerebellum --refine 2     # quartic cost
--crop-side 160 --layers

--max-bytes 5000 --decimals 0
--fill "#1B2A4A" --background "#F3EFE4"
--options-file common/series.opts  # relative to this file
```

- Any number of options per line; blank lines are ignored.
- `#` starts a comment at the start of a line or after whitespace. Inside a
  token (`a#b`) or quotes it is literal, so **quote colours**: `"#1B2A4A"`.
  Unquoted, `--fill #1B2A4A` reads as `--fill` followed by a comment.
- Quoting is shell-like: single quotes are literal, double quotes accept `\"`
  and `\\`, and a backslash outside quotes escapes the next character. Quotes
  cannot span lines.
- **Precedence is by position.** The last occurrence of an option wins, so
  `--options-file icon.opts --name icon-b` overrides the file's `--name`.
  Options before the file are overridden by it.
- Files may include files, resolved relative to the including file. A cycle
  is an error that names the chain. `--options-file` may be given several
  times, and the files are expanded in order.
- A file's first token may be the subcommand (`export`, `list-presets`). It
  must then come before any other options, and it may repeat the subcommand
  already on the command line but not contradict it.
- Other paths, such as `--export-dir`, are relative to the current directory,
  as on the command line.

## Why these defaults

### Refinement, and why the timestep moves with it

The solver is explicit: the diffusion term carries `dt · D / h²` and the
reaction terms carry `dt`. Halve the cell spacing `h`, quarter the timestep
`dt`, and `dt · D / h²` is unchanged — so `dA` and `dB` stay as they are, while
`f`, `k` and `r` scale by `1 / factor²` and the same physical time needs
`factor²` as many generations. `SimRefinement` encapsulates this.

Refining *without* that scaling does not improve resolution. The stripe width
stays roughly constant in cells, so you get more stripes of the same coarseness
rather than the same pattern rendered finer. Measured on Cerebellum: 16.8 cells
per stripe at the base grid, 36.5 at `--refine 2` with scaling.

### The threshold is nowhere near 0.5

`level = B / (A + B)` does not span 0…1. At `f = 0.055, k = 0.062` the two
stable states sit near 0.03 and 0.47, with the histogram valley around 0.27 —
and those move with `f` and `k`. A fixed threshold works for one preset and
fails for the next, so the default runs Otsu's method per snapshot.

### Decimation does almost all the size reduction

Marching squares emits a vertex per crossed grid edge. On a 402-cell Cerebellum
field that is 13,110 points and about 516 KB. At `--tolerance 0.2` it is 1,894
points, with no point moved more than half a point on a 1024 canvas. The two
are visually identical.

The path data is also written compactly. Segments are relative (`l`, `c`,
`s`) between coordinates already rounded to `--decimals`, so positions never
drift. Catmull-Rom curves are C1, so every segment after the first uses the
`s` shorthand, whose implied first control point is the exact reflection.
Leading zeros and redundant separators are dropped.

Where a shape is cut off by a crop or the canvas edge, its contour runs along
the field's border. Those runs are written as straight `l` segments, and the
curves on either side meet them with one-sided tangents, as at the ends of an
open spline. Without this, Catmull-Rom bends at the corner and leaves a notch
or a sliver along the edge. Decimation always keeps the points where a contour
joins or leaves the border, so a run's end can't merge with a crossing just
inside the edge. This makes a file 2.5–4×
smaller than absolute `C` commands with identical geometry: the refine-1
baseline went from 29.9 KB to 15.5 KB.

### Icon Composer size budget

Icon Composer suggests keeping each layer under about 5 KB. `--max-bytes 5000`
holds every written file to that by bisecting the tolerance between
`--tolerance` and 16 cells, measuring the complete document each time. The
search runs per file, so each frame and sweep level gets its own tolerance,
and the log shows it (`fitted to 5000 bytes: tolerance 2.26 cells (11.6 pt)`).
If even 16 cells is too big, the tool writes the smallest result and prints a
warning instead of failing.

Measured on Cerebellum at generation 5200, threshold 0.25, full 1024 canvas:

| Run | Tolerance to fit 5 KB | Result |
|-----|-----------------------|--------|
| `--refine 1 --decimals 0` | 2.3 cells (12 pt) | Nearly indistinguishable from the 58 KB original |
| `--refine 2 --decimals 0` | 3.9 cells (10 pt) | Equally close |
| `--refine 1 --decimals 1` | 4.8 cells (25 pt) | Walls visibly straightened and kinked |
| `--refine 1 --decimals 0 --crop-side 100` | 0.2 (no change needed) | 4.1 KB at full detail |

Decimal places cost far more than they buy. A 1/1024 rounding error is
invisible at any icon size, while every byte spent on it forces a coarser
tolerance. Use `--decimals 0` with `--max-bytes`. A crop helps most of all,
because an icon shows only a few stripes anyway.

### Exporting a series

One run can write snapshots as the pattern develops. Exports start at
`--export-start` and repeat every `--export-step` generations, and the final
generation is always written even if the stepping doesn't land on it. With the
defaults (step = `--generations`, start = step), a run writes a single file.

- **Units.** Export generations and file numbers are base generations, the units
  of `--generations`. `maze-01000.svg` is the same moment at any `--refine`, even
  though `--refine 2` runs 4× as many engine steps to reach it.
- **Names.** Generation numbers are zero-padded to at least five digits
  (`maze-00500.svg`, `maze-12000.svg`), so a run's files sort in order. Longer
  numbers aren't truncated (`maze-120000.svg`). Existing files are overwritten.
- **Threshold.** Otsu picks the level separately for each frame, so stripe widths
  can shift slightly between frames. Pass `--threshold` to fix the level for a
  consistent sequence.

### Threshold sweeps

The isoline level sets stripe thickness and decides where islands merge or
split. A sweep traces each exported snapshot at several levels in one run,
with no extra simulation:

```
turingtool export --refine 1 --threshold 0.15 --threshold-step 0.05 \
    --threshold-limit 0.35 --export-dir sweep
```

This writes `maze-06000_150.svg` through `maze-06000_350.svg`.

- **Levels** are `--threshold`, then one `--threshold-step` at a time while they
  stay at or below `--threshold-limit`. The limit is included only if a step
  lands on it, so 0.20 by 0.03 to 0.30 gives 0.20, 0.23, 0.26 and 0.29.
- **Suffix** `_NNN` is the level rounded to three decimal places: 0.25 → `_250`,
  0.05 → `_050`. It appears only during a sweep. A plain `--threshold` run keeps
  `maze-06000.svg`.
- **Range.** All three options are required together, the levels must lie in
  [0, 1), and the step must be at least 0.001 so each level gets its own suffix.
  The level field rarely spans that whole range: Cerebellum's two states sit
  near 0.03 and 0.47. Useful sweeps run roughly from 0.1 to 0.4, and lower
  levels give thicker stripes.
- **With a series**, every export generation is written at every level
  (`maze-01000_150.svg` … `maze-02000_350.svg`). `--layers` adds
  `_NNN-background` / `-foreground` files.

### Centre seeding: the generation count picks the look

`--seeding center` grows the pattern outward from a single patch, so
`--generations` decides what you get, not just how settled it is. Measured on
Cerebellum (base generations; the same at `--refine 1` and `--refine 2`):

| Generations | Result |
|-------------|--------|
| 6000 (default) | A circular, four-fold symmetric medallion touching the edge midpoints, with empty corners |
| 12000 | Fills the square and keeps the four-fold symmetry. Use this for a full-bleed symmetric field |
| 24000 | The fronts have met across the wrapped edges and keep reorganising; the symmetry decays toward two-fold |

```
turingtool export --seeding center --generations 12000 --refine 2 --name coral
```

The run is deterministic, with no random seed involved. Other presets grow at
different rates, so check a quick `--refine 1` run before committing to a
refined one.

### Crop for an icon; do not shrink

A full field is illegible below roughly 80 points. A 160-cell window of the
same field stays readable at 40 and carries a fraction of the nodes. Use
`--crop-side 160` rather than scaling the whole pattern down.

## Icon Composer handoff

```
turingtool export --preset Cerebellum --refine 2 \
    --crop-side 160 --canvas 1024 --layers --name icon \
    --max-bytes 5000 --decimals 0
```

This writes `icon-06000.svg`, `icon-06000-background.svg` and
`icon-06000-foreground.svg`. Import
the two layer files into Icon Composer as separate layers and let it apply the
glass material. Do not bake shadows, gradients or highlights into the artwork —
iOS 27 applies refraction per layer group, and pre-shaded layers fight it.

## Architecture notes

Reusable pieces live in `Core/` so the app can gain an export feature later
without moving code:

| File | Role |
|------|------|
| `ScalarField` | Grid of samples; `levels(of:)` wraps a snapshot |
| `FieldPoint` | Point in cell units, free of CoreGraphics |
| `FieldRegion` | Crop window in cell units |
| `OtsuThreshold` | Isoline level selection |
| `IsoContour` | One traced ring |
| `IsoContourExtractor` | Marching squares, edge-keyed joining |
| `ContourSimplifier` | Ramer-Douglas-Peucker |
| `SVGPathBuilder` | Catmull-Rom → cubic Bézier, compact relative path data |
| `SVGDocument` | SVG wrapper and layer splitting |
| `PatternVectorizer` | The whole pipeline as one value type; `trace` then `render` |
| `SizeLimitedVectorizer` | Bisects the tolerance to fit `--max-bytes` |
| `OptionsFile` | Tokenizes and expands `--options-file` before parsing |
| `SimRefinement` | Grid/timestep scaling |
| `SimPreset` | Canonical `(f, k)` table |
| `SeededGenerator` | SplitMix64, for reproducible runs |

These are listed in the `TuringTool` membership exceptions in
`project.pbxproj`. A new Core file needs adding there to reach the tool;
anything added under `TuringTool/` is picked up automatically, because that
folder is a synchronized root group.

**Shared Core types must be `nonisolated`.** The app target builds with
`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and the tool does not. An
unannotated struct in `Core/` is therefore `@MainActor` in the app, and
`SimEngine`, which runs on `@SimActor`, can't use it. Declare new Core value
types as `nonisolated struct` / `nonisolated enum`.

Unit tests for the pipeline, plus a check that the gather Laplacian matches
the old `DiffusionLink` scatter, are in `TuringSimTests/`.

### Diffusion

`SimEngine` now applies the 9-point Laplacian directly as a gather instead of
walking precomputed `DiffusionLink` adjacency lists. The stencil is symmetric
under offset negation, so the two are arithmetically identical — verified to
floating-point rounding — but the gather drops one heap allocation per cell and
the pointer chase that went with it. At 402² that was 161,604 nested arrays
traversed every generation.

### Known loose ends

- `SimSelectView` builds its menu from `TuringMapLabels.labels.keys`, so the
  order changes from launch to launch. Iterating `SimPreset.all` would make it
  stable.
- `architecture.md` documents a `SimEngine.snapshots()` AsyncStream that is not
  in the source.
