# icon-dev

This directory holds a working copy of the TuringSim app icon and the files
used to generate it, as well as files for icon experiments.

`AppIcon.icon` is the working copy of the TuringSim icon. It is copied by hand
into `../App/AppIcon.icon` for use in the app.

`app-icon.opts` is the options file used by TuringTool to generate the SVG
files used in `AppIcon.icon`. The SVG files are generated in `../tmp`, which is
not checked into the repo. The options files use `--export-dir tmp`, so run
them from the repo root:

```sh
mkdir -p tmp
scripts/build-turing-tool
scripts/run-turing-tool --options-file icon-dev/app-icon.opts
```

Then import `appicon-04200-background.svg` and `appicon-04200-foreground.svg`
from `tmp` into `icon-dev/AppIcon.icon` with Icon Composer, and copy the
updated icon to `App/AppIcon.icon`.

`shield-icon.opts` is the working copy of `app-icon.opts`. Both currently write
the same file names, so running one overwrites the other's output. Any other
icon options files are either experiments or alternate icons.

The sweep options files are experiments that vary either the number of
simulation generations or the foreground/background threshold (which affects
line width).
