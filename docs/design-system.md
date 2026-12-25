# Design system

Quiet surfaces, one accent colour, standard Material 3 parts. Dark by default, with a light theme and "like the phone".

**All colours and text styles are defined in [app_theme.dart](../lib/core/theme/app_theme.dart).** Widgets take them from `Theme.of(context)`. There are no colour values in widgets.

## Colour

| Role | Name in the theme | Dark | Light |
|---|---|---|---|
| Page | `surface` | `#0D0F14` | `#F6F6FA` |
| Card | `surfaceContainerLow` | `#14161D` | `#FFFFFF` |
| Sheet | `surfaceContainer` | `#181B23` | `#F0F0F6` |
| Dialog | `surfaceContainerHigh` | `#1D202A` | `#E9EAF1` |
| Text | `onSurface` | `#F0F0F5` | `#15161C` |
| Quiet text | `onSurfaceVariant` | `#A6AABF` | `#555A70` |
| Outline of a control | `outline` | `#787D96` | `#787D93` |
| Error, late | `error` | `#FF8A8A` | `#B3261E` |
| Done | `StatusColors.success` | `#63D49A` | `#19754A` |
| Warning | `StatusColors.warning` | `#F5C26B` | `#8A5A00` |

**Accent.** The user picks Indigo, Cyan, Purple, Orange or Rose. Each has a bright version for dark surfaces and a deep one for light surfaces, in [accent.dart](../lib/core/theme/accent.dart).

**Contrast.** Text reaches at least 4.5:1, and icons and the outline of buttons 3:1, for every accent in both themes. The hairlines around fields and between rows are fainter on purpose. The hint in a field shows where it is. [theme_test.dart](../test/core/theme_test.dart) computes it, so a new colour that is too weak fails the tests.

## Text

The phone's own font. Nothing is downloaded. Use the names of the theme, such as `titleMedium` or `bodyMedium`, and do not set sizes in widgets.

Text can be enlarged in the phone's settings. Every screen is tested at double size on a small phone.

## Space and shape

`Gaps` in the theme file: 4, 8, 12, 16, 24 and 32. Corners: cards 18, buttons and fields 14, chips 12, sheets 28.

## Parts to use

| Part | For |
|---|---|
| `PageList`, `PageWidth` | A scrolling page. Lines stay readable on tablets |
| `CardGroup`, `SectionTitle` | Rows that belong together, and their heading |
| `SpreadLine` | Two things at the ends of a line, below each other with large text |
| `Live` | A value from the database: loading, error, content |
| `showSheet` | A sheet above tabs and microphone. With `holdsWork` it has a button to close it and cannot be swiped away |
| `Notice` | An empty list or a failure, with what to do |
| `confirm` | A question before something that matters. Closing means no |
| `askForText` | One line of text in a dialog. It asks before a change is lost |
| `showDone`, `changeWithUndo`, `attempt` | Saying what happened, offering Undo, reporting a failure |

They are in [core/widgets](../lib/core/widgets/).

## Rules for a new screen

1. Colours and text styles from the theme.
2. A standard Material control where there is one. It brings names, states and sizes for screen readers.
3. `IconAction` for a button that has only an icon. Its name is the tooltip and also the label, which Android needs. The layout test finds buttons without a name.
4. Touch targets of 48 or more.
5. State never by colour alone. "Late" is also written.
6. Nothing works only by swiping or holding.
7. Add the screen to [layout_test.dart](../test/app/layout_test.dart). It opens every page on a small phone, with double text size, in landscape and on a tablet, and fails if something does not fit. [words_test.dart](../test/app/words_test.dart) uses the real font and finds words and messages that are cut or broken.

## Words

- Say what happened and what to do. "The AI provider did not accept your key.", not "Error 401".
- Plain words and the same word for the same thing: workspace, reminder, step, floating button.
- Sentence case. No emoji.
