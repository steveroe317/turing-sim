# TuringSim App Icon — Design Notes

Notes on designing the TuringSim app icon for iOS, iPadOS and macOS (26/27, Liquid Glass), covering default, dark and mono (clear and tinted) appearances.

![Icon color options mockup](icon-color-options.png)

*`icon-color-options.png`: flat mockups without Liquid Glass effects, shown on a light and a dark wallpaper. Columns: exact simulation colors, option A (default/dark), option B (default/dark), mono clear, mono tinted. The default background shown here was later softened; see below.*

![Softened default background options](icon-default-softened-options.png)

*`icon-default-softened-options.png`: the original option A default compared with three softened backgrounds. The icon uses option 1's background with option 2's deeper rust; see below.*

## Source artwork

- **Foreground:** `appicon-04200-foreground.svg`, exported by TuringTool with `app-icon.opts` (*Cerebellum*, 4,200 generations from a central seed). It is a single even-odd path with a flat rust fill on a 1024×1024 canvas. The fill was `#AE5C26` when these notes were written; `app-icon.opts` now writes `#A9531E`. The fill doesn't matter in the icon, which overrides it with Solid fills (see the checklist).
- **Background:** TuringTool also writes `appicon-04200-background.svg`, a solid pale aqua square (`#9CEBED` at the time; `#B8F3F4` now). The icon doesn't use it: Icon Composer's own gradient fill replaces it.
- The motif is one bold, centered shape with fourfold symmetry. Its outline stays recognizable at small sizes. The narrow inner gaps fill in at Settings and Spotlight sizes, which is acceptable.

## Apple's guidance that applies here

- **One layered Icon Composer file.** Mark each layer for **default, dark and mono**. The mono setting drives all four clear and tinted variants (clear light, clear dark, tinted light, tinted dark). The system generates any variant you don't provide, but variants you design yourself look better.
- **Prefer Icon Composer over a flat PNG.** From a bitmap, the system guesses a two-layer split and leaves small details out of the glass effects.
- **Keep the design the same across appearances.** Change colors between modes, but don't swap elements in or out.
- **Dark icons are more subdued**, and clear and tinted icons more so. Base the dark icon on the light one, using complementary colors and avoiding anything overly bright.
- **Keep the background simple:** a solid color or gradient. Icon Composer supplies the background fill, so you don't need to import one.
- **Use vector layers with crisp edges.** Avoid soft or feathered edges, and don't bake in shadows, blurs or highlights; the system draws those.
- **Provide square, unmasked layers.** The system applies the rounded-corner mask on iOS, iPadOS and macOS, so keep the motif centered.
- **Mono:** use a wide range from dark to light, keep at least part of the foreground white or near-white, and test with light tint colors such as yellow, since users can choose them.
- **Glass placement:** Liquid Glass properties (highlights, refraction, translucency) apply to foreground layers and groups; the background fill only receives the overall lighting. Put the pattern in a group and set effects at the group level, so each blob doesn't get its own highlight.
- **Highlights:** use **inside** when the foreground is darker than the background, and **outside** when the background is darker than the foreground.
- **iOS 27 rendering** is sharper and less translucent than iOS 26 and no longer has the motion-based shimmer. Review translucency on each icon; Apple doesn't adjust existing icons for you.

## Decision: match the simulation's colors (option A), tuned

The simulation's colors are a complementary pair, rust on pale aqua. That orange–cyan contrast is the app's most recognizable visual trait, and a pale aqua icon stands out on a Home Screen. A white system background (option B) makes the icon look generic.

General rule behind the choice:

- If the simulation background is **neutral** (black, white, gray), use the system background and tune only the pattern color.
- If the simulation background is **distinctive** (as here), build a custom gradient from it in default mode and darken it, rather than switching to neutral, for dark mode.
- If users can change simulation colors, choose a signature color and use system backgrounds instead.

Exact matching isn't the goal. Colors chosen for a full-screen simulation shift once they're shrunk, lit and given highlights, so treat the simulation's colors as a brand reference and adjust from there.

### Softening the default background

The first default gradient (`#B8F3F4` → `#86DDE0`) caused an op-art shimmer. The cause was mainly saturation: a saturated cyan against a saturated orange, two near-opposite hues, makes their shared edges seem to vibrate. The fix is to lower the aqua's saturation (HSL saturation from about 0.73 to 0.37), lighten it slightly, and deepen the rust a little for more value contrast.

| Option | Background (top → bottom) | Pattern | HSL saturation | Contrast (top / bottom) |
|---|---|---|---|---|
| Original A | `#B8F3F4` → `#86DDE0` | `#A9531E` | 0.73 | 4.4 / 3.4:1 |
| **1 Softer (background chosen)** | `#CFEBEA` → `#AFD6D6` | `#A9531E` | 0.41 | 4.2 / 3.4:1 |
| 2 Softer + paler | `#DCEFEE` → `#BEDFDF` | `#9E4C1C` | 0.37 | **5.0 / 4.2:1** |
| 3 Misty | `#D6E6E5` → `#B9CFCF` | `#9E4C1C` | 0.24 | 4.7 / 3.7:1 |

Option 2 removes the shimmer, has the best contrast, and still reads as aqua. Option 3 starts to look gray-green and loses the teal identity; option 1 doesn't improve value contrast with the original rust. The dark variant doesn't need this change, since its teal is already muted and its orange much lighter.

**Decision:** the icon uses option 1's background (`#CFEBEA` → `#AFD6D6`) with option 2's deeper rust (`#9E4C1C`). With that rust, option 1 reaches about 4.8 / 3.8:1. It isn't perfect, but it will do for now. Option 2's background is the next thing to try if the icon needs more contrast. Every color in `icon.json` is stored as sRGB, so the values match the hex codes here exactly. Icon Composer's color tools can switch a color to Display P3 and keep its numbers, which changes the color, so check `icon.json` after editing colors there.

## Color specification (starting values)

| Appearance | Background (top → bottom) | Pattern | Highlights | Approx. contrast |
|---|---|---|---|---|
| Exact simulation (reference) | `#9CEBED` solid | `#AE5C26` | — | 3.6:1 |
| **Default** | `#CFEBEA` → `#AFD6D6` | `#9E4C1C` | inside | 3.8–4.8:1 |
| **Dark** | `#1F5357` → `#10363A` | `#E68445` | outside | 3.2–4.8:1 |
| **Mono** (clear and tinted) | system | `#FFFFFF` | — | system-dependent |

Alternative dark (option B): system dark background (about `#3A3A3C` → `#1C1C1E`) with `#E68445`, about 4.2–6.3:1. It has more contrast but loses the teal identity.

Contrast is the WCAG ratio between the pattern and the top and bottom of the background gradient. These are flat estimates; Icon Composer's lighting lifts the top of the icon, so confirm the values in its previews before committing.

## Icon Composer setup checklist

1. Import `appicon-04200-foreground.svg` as the single foreground layer and put it in a group.
2. **Pattern fill: use Solid, not Automatic.** Automatic (the default) takes the color baked into the SVG, which is wrong in every mode here. Select the pattern layer, choose **All** from the Color pop-up menu, set **Fill → Solid** and enter `#9E4C1C` as the main value.
3. **Pattern fill for dark:** with Dark selected in the canvas, choose **Vary for Dark** on the fill and set `#E68445`.
4. **Pattern fill for mono:** with Mono selected, choose **Vary for Mono** and set white. Set it explicitly; the docs don't say what Automatic does to a colored layer in mono.
5. **Background:** select the icon in the sidebar, set **Fill → Gradient** to `#CFEBEA` → `#AFD6D6`, then use **Vary for Dark** for `#1F5357` → `#10363A`. Leave mono on the system setting. Don't import the background SVG.
6. **Highlights:** set the group's Specular to Inside for default and use **Vary for Dark** to set Outside. Tune translucency and shadow at the group level.
7. Preview all six appearances (default, dark, clear light/dark, tinted light/dark), including a yellow tint and the system transparency slider extremes. Lighting brightens the top of the icon, so confirm the default colors in the preview.
8. Check small sizes (Settings, Spotlight, notifications, the Mac Dock and Finder) to confirm the outline still reads.

Keeping the colors as Solid fills in the `.icon` file also means that replacing the pattern with a new TuringTool export (Composition → Image → Replace) won't change them.

## Sources

- [Human Interface Guidelines: App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons)
- [Human Interface Guidelines: Dark Mode](https://developer.apple.com/design/human-interface-guidelines/dark-mode)
- [Creating your app icon using Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)
- [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
- [WWDC25: Say hello to the new look of app icons](https://developer.apple.com/videos/play/wwdc2025/220)
- [WWDC25: Create icons with Icon Composer](https://developer.apple.com/videos/play/wwdc2025/361)
- [WWDC26 session 8012: Icon Composer Q&A](https://developer.apple.com/videos/play/wwdc2026/8012/)
- [Icon Composer](https://developer.apple.com/icon-composer/)
