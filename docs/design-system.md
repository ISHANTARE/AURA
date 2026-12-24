# Design system

Soft dark interface, indigo accent, Inter typeface, rounded cards. A light theme exists but is unfinished. Tokens are in [lib/core/constants/](../lib/core/constants/), themes in [lib/core/theme/](../lib/core/theme/).

## Colour

Use the `…Of(context)` helpers in `AuraColors`. The plain constants are dark-only, and using them directly is what breaks light mode (K-101).

| Role | Dark | Light |
|---|---|---|
| Background | `#0D0F14` | `#F6F8FA` |
| Card | `#13151C` | `#FFFFFF` |
| Elevated | `#1C1F2B` | `#EFF2F6` |
| Hover | `#222536` | `#E2E8F0` |
| Border | `#2A2D3E` | `#CBD5E1` |
| Text, primary | `#F0F0F5` | `#0F172A` |
| Text, secondary | `#8A8EA8` | `#475569` |
| Text, muted | `#4A4E6A` | `#94A3B8` |

Status colours, the same in both themes: blue `#4FC3F7`, orange `#FF9966`, red `#FF5C72`, green `#4ADE80`, purple `#C084FC`.

**Accents the user can pick:** Indigo `#7B6FF0` (default), Cyber Cyan `#22D3EE`, Electric Purple `#C084FC`, Sunset Orange `#FF9966`, Rose Gold `#F472B6`.

`accentLime` is an old name for the default indigo. It is still used on about 35 lines, which do not follow the user's accent. The real lime, `#C8FF00`, survives as the default workspace colour.

### Contrast

WCAG AA needs 4.5:1 for normal text and 3:1 for large text and controls. Measured on card backgrounds:

| Pair | Dark | Light |
|---|---|---|
| Primary text | 16.1 | 17.9 |
| Secondary text | 5.7 | 7.6 |
| **Muted text** | **2.3** | **2.6** |
| **Border of an empty checkbox** | **1.3** | **1.5** |
| Indigo as text | 4.7 | **3.9** |
| Red as text | 6.1 | **3.0** |
| Orange, blue, green as text | 8.7 to 10.5 | **1.7 to 2.1** |

White text on accent buttons fails on all five: indigo 3.9, rose 2.7, purple 2.6, orange 2.1, cyan 1.8. Black text on the same colours scores 5.4 to 11.6. (K-98)

## Type

Inter, through `google_fonts`. The font files are not bundled, so the app downloads them from Google on first use (K-102).

| Style | Size | Weight |
|---|---|---|
| `display` | 40 | 800 |
| `headline` | 28 | 700 |
| `screenHeader`, `sectionHeader` | 20 | 600 |
| `cardTitle` | 16 | 600 |
| `bodyPrimary` | 15 | 400 |
| `body` | 14 | 400 |
| `bodySmall` | 13 | 400 |
| `caption` | 12 | 400 |
| `label` | 11 | 500 |
| `buttonPrimary` | 15 | 700 |

Styles carry no colour. Set one, or the text falls back to plain white in dark mode and slate in light mode (K-100).

## Spacing and shape

4, 8, 16, 24, 32, 48 and 64 (`xs` to `xl3`). Bottom bar and app bar are 56 high. There is no token for corner radius, so 220 values are written by hand, mostly 12, 8 and 16.

Primary buttons use a minimum size of `Size(0, 52)`. Do not make the minimum width infinite: it crashes buttons inside a `Row`.

## Icons

Lucide only, no emoji ([ADR-012](decisions.md#architecture-decisions)). `sync_status_badge.dart` still uses four Material icons.

`lucide_icons` is abandoned. `lucide_icons_flutter` is the maintained replacement.

## Motion

Home cards fade in over 600 ms each time the tab opens, the orb pulses continuously, and nothing follows the system's "remove animations" setting. Tokens in `durations.dart` are unused.

## Accessibility

Today there are no `Semantics` widgets or semantic labels, and three tooltips in the whole app. Four of the five bottom tabs have no name for a screen reader. Several touch targets are under 48 dp. (K-99)

## Rules for new UI

1. Colours from context helpers or `Theme.of(context)`, never a hex value in a widget.
2. Text styles from the type scale, always with a colour.
3. Standard Material controls where they exist. They bring labels, states and sizes for free.
4. A tooltip on every icon-only button, and 48 dp for every touch target.
5. Check each screen at 360 dp wide, at 200% text size, and in both themes.

## History

The first design, July 2026, was hard-edged: black, 2 px white borders, square corners, lime. The current soft style replaced it in August and September. Lime defaults, "neubrutalism" comments and the unused `floating_orb.dart` are leftovers.

The images in [screenshots-by-ishan/](../screenshots-by-ishan/) were taken on 27 and 29 August 2026, before the current interface. Do not use them for the store listing.
