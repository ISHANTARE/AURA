# Design system

AURA's own look: dark, framed cards, small spaced capitals, and the glowing "A". Dark by default, with a light theme and "like the phone".

**The look belongs to the owner.** They asked for it back after the rewrite of December 2026 had replaced it. Show a picture and get a yes before you change how something looks.

**All colours and text styles are defined in [app_theme.dart](../lib/core/theme/app_theme.dart).** Widgets take them from `Theme.of(context)`. Only the orb has colours of its own, because it looks the same in both themes.

## Colour

| Role | Name in the theme | Dark | Light |
|---|---|---|---|
| Page | `surface` | `#0D0F14` | `#F6F8FA` |
| Card | `surfaceContainerLow` | `#13151C` | `#FFFFFF` |
| Sheet, dialog | `surfaceContainer`, `surfaceContainerHigh` | `#1C1F2B` | `#EFF2F6` |
| Frame of a card | `outlineVariant` | `#2A2D3E` | `#CBD5E1` |
| Text | `onSurface` | `#F0F0F5` | `#0F172A` |
| Quiet text | `onSurfaceVariant` | `#8A8EA8` | `#475569` |
| Outline of a control | `outline` | `#787D96` | `#64748B` |
| Error, late | `error` | `#FF5C72` | `#B3261E` |
| Done | `StatusColors.success` | `#4ADE80` | `#19754A` |
| Warning | `StatusColors.warning` | `#FF9966` | `#8A5A00` |
| Event | `StatusColors.event` | `#4FC3F7` | `#0369A1` |

**Accent.** The user picks Indigo, Cyan, Purple, Orange or Rose. Each has a bright version for dark surfaces and a deep one for light surfaces, in [accent.dart](../lib/core/theme/accent.dart).

**Tints.** The time of an item, the icon of an alarm and the icon of a workspace sit on a pale wash of their own colour: `tint(color)` for the ground and `onTint(color)` for what is on it.

**Contrast.** Text reaches at least 4.5:1, and icons and the outline of buttons 3:1, for every accent in both themes. The frames of cards and fields are fainter on purpose. The hint in a field shows where it is. The text on a bright button is dark. [theme_test.dart](../test/core/theme_test.dart) computes it, so a new colour that is too weak fails the tests.

## Text

Inter, in five weights, from `assets/fonts`. Nothing is downloaded while the app runs. The files hold Latin, Greek and Cyrillic letters. Everything else, such as Hindi, comes from the phone's font by itself. Use the names of the theme, such as `titleMedium` or `bodyMedium`, and do not set sizes in widgets.

**Capitals.** Page titles, headings of lists, main buttons and counters are drawn in capitals with `Caps`. Write the text normally, `Caps('Mark as done')`. A screen reader then hears words, not letters. Names of items and longer sentences are never in capitals.

Text can be enlarged in the phone's settings. Every screen is tested at double size on a small phone.

## Space and shape

`Gaps` in the theme file: 4, 8, 12, 16, 24 and 32. Corners: cards 16, buttons and fields 12, chips 10, sheets 24, dialogs 20.

## Icons

Thin line icons from [Lucide](https://lucide.dev), in [app_icons.dart](../lib/core/theme/app_icons.dart), named by what they mean in AURA. Do not use Material's `Icons` next to them.

The font has all icons of Lucide. A release build keeps only those that are used. The file came from the package `lucide_icons_flutter` 4.0.5. AURA does not depend on the package, because it adds several fonts of other weights.

To add an icon: find its name on lucide.dev, look up the code of that name in `codepoints.json` of the package [`lucide-static`](https://www.npmjs.com/package/lucide-static), add it to `AppIcons`, and look at it on the screen. Codes can differ between versions. If the new icon is not in the font, replace the font and check all icons.

## Parts to use

| Part | For |
|---|---|
| `PageList`, `PageWidth` | A scrolling page. Lines stay readable on tablets |
| `CardStack` | A list of items, each on a card of its own |
| `CardGroup`, `SectionTitle` | Rows that belong together on one card, and the heading of a list |
| `Caps` | Text in capitals that a screen reader reads as words |
| `Orb`, `Breathing` | The "A" that starts to listen. It does not move if the phone is set to show no animations |
| `PillBar` | The five tabs. The open one is a coloured pill with its name |
| `TintedIcon` | An icon on a wash of its own colour |
| `SpreadLine` | Two things at the ends of a line, below each other with large text |
| `Live` | A value from the database: loading, error, content |
| `showSheet` | A sheet above the tabs and the orb. With `holdsWork` it has a button to close it and cannot be swiped away |
| `Notice` | An empty list or a failure, with what to do |
| `confirm` | A question before something that matters. Closing means no |
| `askForText` | One line of text in a dialog. It asks before a change is lost |
| `showDone`, `changeWithUndo`, `attempt` | Saying what happened, offering Undo, reporting a failure |

They are in [core/widgets](../lib/core/widgets/).

## Rules for a new screen

1. Colours and text styles from the theme.
2. A standard Material control where there is one, in the shapes of the theme. It brings names, states and sizes for screen readers.
3. `IconAction` for a button that has only an icon. Its name is the tooltip and also the label, which Android needs. The layout test finds buttons without a name.
4. Touch targets of 48 or more.
5. State never by colour alone. "Late" is also written.
6. Nothing works only by swiping or holding.
7. Add the screen to [layout_test.dart](../test/app/layout_test.dart). It opens every page on a small phone, with double text size, in landscape and on a tablet, and fails if something does not fit. [words_test.dart](../test/app/words_test.dart) uses the real font and finds words and messages that are cut or broken.

## Words

- Say what happened and what to do. "The AI provider did not accept your key.", not "Error 401".
- Plain words and the same word for the same thing: workspace, reminder, step, floating button.
- Sentence case in the code. `Caps` draws the capitals. No emoji.
