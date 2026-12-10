# icon-dev

This directory holds a working copy of the TuringSim app icon, the files used
to generate its artwork, the design notes behind it, and files for icon
experiments.

## Contents

| File | Purpose |
|------|---------|
| `AppIcon.icon` | Working copy of the icon, an Icon Composer document. Copy it by hand into `../App/AppIcon.icon` for use in the app. |
| `app-icon.opts` | TuringTool options that generate the icon's pattern. |
| `shield-icon.opts` | Working copy of `app-icon.opts`, currently identical. Both write the same file names, so running one overwrites the other's output. |
| `test-icon.opts` | An experiment with a later generation and higher threshold. |
| `sweep-generation.opts` | Exports the pattern every 200 generations up to 6,000, to choose a generation count. |
| `sweep-threshold.opts` | Exports one snapshot at thresholds from 0.05 to 0.95, which changes the line width. |
| `icon-design-notes.md` | Apple's guidance, the color choices for each appearance, and an Icon Composer checklist. |
| `icon-color-options.png`, `icon-default-softened-options.png` | Color mockups referenced by the design notes. |

## How the icon is built

The icon has one image layer: the pattern, as a single SVG path. Everything
else is set in Icon Composer and stored in `AppIcon.icon/icon.json`:

- the background, a linear gradient, with a separate dark-mode gradient;
- the pattern's color, as a Solid fill for default, dark and tinted
  appearances;
- the group's glass settings: specular highlights (inside by default, outside
  in dark mode), translucency and shadow.

Because the colors are Solid fills, the `--fill` and `--background` values in
the options files don't reach the icon. They only color the SVG files, which
helps when previewing them.

## Regenerating the pattern

The options files use `--export-dir tmp`, so run them from the repo root.
`tmp/` is not checked in.

```sh
mkdir -p tmp
scripts/build-turing-tool
scripts/run-turing-tool --options-file icon-dev/app-icon.opts
```

This writes `tmp/appicon-04200.svg` and, because of `--layers`,
`appicon-04200-background.svg` and `appicon-04200-foreground.svg`. Only the
foreground file is used.

To update the icon:

1. Open `icon-dev/AppIcon.icon` in Icon Composer.
2. Select the pattern layer and replace its image with
   `tmp/appicon-04200-foreground.svg` (Composition → Image → Replace). The
   layer's colors and the group's glass settings are kept.
3. Preview every appearance and the small sizes, as in the checklist in
   `icon-design-notes.md`.
4. Copy the updated `AppIcon.icon` to `App/AppIcon.icon`.

See [../docs/svg-export.md](../docs/svg-export.md) for all TuringTool options.
