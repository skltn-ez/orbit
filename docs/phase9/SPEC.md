# Phase 9 — Appearance (colour themes)

**Beginner summary.** Orbit is dark. It stays dark. This phase adds a
Settings → Appearance screen where you pick a colour theme for the whole
app: Blocks (the current look, the default), Catppuccin, Tokyo Night, Nord,
Gruvbox, or your own colours. A theme changes the *colours*, not the
meaning of the colours: habits are still the accent colour, Fuel is still
the food colour, Wallet the money colour, Plan the training colour, and the
coral alert colour still means "over budget" or "delete this". Every theme
is checked so text stays readable (WCAG AA, 4.5:1). If a theme's colours
are not readable, the app says so before you save.

## Scope

- Dark only. No light mode, no system-follow mode, no Material You.
- Presets: Blocks (default, exactly today's `tokens.json` values),
  Catppuccin (Mocha), Tokyo Night, Nord, Gruvbox (dark).
- Custom: eight picks — Background, Cards, Text, Habits, Fuel, Wallet,
  Plan, Alerts. Everything else is derived.
- Stored in the drift DB (`app_settings`, schema v6) so a backup carries
  the theme. No new packages.

## The palette model

`lib/core/theme/orbit_palette.dart` holds an immutable `OrbitPalette` with
every colour `OrbitColors` has. `OrbitColors` is built from a palette
(`OrbitColors.fromPalette`), and `buildOrbitTheme(palette)` builds the
`ThemeData`.

A palette has these tokens:

| token | meaning |
| --- | --- |
| `ground` | app background |
| `surface` | cards, rows, sheets, segmented track |
| `surfaceNav` | floating nav bar fill |
| `hairline` | borders, dividers, empty heatmap cells |
| `ink` | primary text |
| `muted` | secondary text, inactive nav |
| `onBlock` | text and icons on colour blocks |
| `habit` `food` `money` `train` `alert` | the five role colours |
| `habitMid` `habitLow` | heatmap intensities |
| `blockTrack` | progress track on a colour block |

### Derived colours

Presets and custom themes only need the base picks. The rest is computed:

- `surfaceNav` = `ground` blended 75% toward `surface`
- `hairline` = `surface` blended 4% toward `ink`
- `habitMid` = `habit` blended 35% toward `ground`
- `habitLow` = `habit` blended 60% toward `ground`
- `blockTrack` = `onBlock` at 18% alpha
- custom `muted` = `ink` blended 30% toward `ground`
- custom `onBlock` = the darker of `ground` and `surface`

Blocks is an explicit palette, not a derived one, so the default look is
byte-for-byte today's values (the new `token_test` and `palette_test` both
prove it).

### Presets (published hex values)

| role | Catppuccin Mocha | Tokyo Night | Nord | Gruvbox dark |
| --- | --- | --- | --- | --- |
| ground | `#11111B` crust | `#16161E` bg_dark | `#2E3440` nord0 | `#282828` bg0 |
| surface | `#1E1E2E` base | `#1A1B26` bg | `#3B4252` nord1 | `#3C3836` bg1 |
| ink | `#CDD6F4` text | `#C0CAF5` fg | `#ECEFF4` nord6 | `#EBDBB2` fg1 |
| muted | `#A6ADC8` subtext0 | `#A9B1D6` fg_dark | `#D8DEE9` nord4 | `#BDAE93` fg3 |
| habit | `#CBA6F7` mauve | `#BB9AF7` purple | `#BC96B5` | `#D3869B` purple |
| food | `#F9E2AF` yellow | `#E0AF68` yellow | `#EBCB8B` nord13 | `#FABD2F` |
| money | `#A6E3A1` green | `#9ECE6A` green | `#A3BE8C` nord14 | `#B8BB26` |
| train | `#89B4FA` blue | `#7AA2F7` blue | `#88C0D0` nord8 | `#83A598` |
| alert | `#F38BA8` red | `#F7768E` red | `#DB868D` | `#FB5F4A` |
| onBlock | crust | bg_dark | nord0 | bg0 |

### Colours adjusted for contrast

Published values that failed 4.5:1 were lightened as little as possible:

- **Nord habit** `nord15` `#B48EAD` → `#BC96B5` (4.38:1 on `nord0`).
- **Nord alert** `nord11` `#BF616A` → `#DB868D` (3.0:1 on `nord0`).
- **Gruvbox alert** bright red `#FB4934` → `#FB5F4A` (4.28:1 on `bg0`).

Catppuccin and Tokyo Night use their published colours unchanged. All five
presets pass every contrast rule in `test/theme/palette_test.dart`.

### Licences

All four schemes are MIT. Each entry (name, link, copyright line) is in
`THIRD_PARTY_NOTICES.md`. Only hex values are used — no code, no theme
files.

## Storage (schema v6)

New additive table:

```sql
CREATE TABLE app_settings (
  key   TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL
);
```

Keys:

- `theme.preset` — a preset id (`blocks`, `catppuccin`, `tokyo-night`,
  `nord`, `gruvbox`) or `custom`.
- `theme.custom` — JSON of the eight picks plus `from` (the preset it was
  copied from): `{"ground":"#...","surface":"#...","ink":"#...",
  "habit":"#...","food":"#...","money":"#...","train":"#...",
  "alert":"#...","from":"nord"}`.

Missing or invalid values fall back to Blocks. Restore validation requires
`app_settings` only when the backup's `user_version >= 6`, so v2–v5 backups
still restore and migrate.

## Appearance screen

Settings gets a row **Appearance** (palette icon) → `/settings/appearance`.

- Section label "Colour theme", then one card per preset: name in its own
  `ink` on its own `ground`, a row of five dots (`habit`, `food`, `money`,
  `train`, `alert`) with the `habit` dot drawn as a pill. The selected card
  has a 2 px `habit` ring and a check. Tap applies immediately.
- Last card: **Custom**. Tapping it copies the current preset into
  `theme.custom` (if there is none), selects `custom` and opens the
  "Your colours" sheet.
- "Your colours" rows: Background, Cards, Text, Habits, Fuel, Wallet, Plan,
  Alerts — colour circle, name, hex, chevron. Tapping a row opens a picker
  sheet: about 24 curated swatches for that role plus a `#RRGGBB` field
  (validated). No package.
- Live check: if any block colour is under 4.5:1 with `onBlock`, or Text is
  under 4.5:1 on Background or Cards, the failing row shows a coral
  "Text on <role> would be hard to read" and Save is disabled.
- "Reset to <preset>" restores the picks copied from `from`.
- Switching themes animates through `AnimatedTheme` (`MaterialApp`'s
  `themeAnimationDuration`) with `OrbitMotion`; instant when
  `disableAnimations` is on. System status and navigation bar colours follow
  `ground`.

## Tests

- Contrast + preset unit tests (`test/theme/palette_test.dart`).
- Appearance widget tests: six cards, tapping Nord changes the app's
  ground colour, custom save disabled on a bad contrast pick, hex
  validation, reset. Provider test: invalid JSON falls back to Blocks.
- Widget teardown follows DECISIONS #21: unmount → pump →
  `pump(Duration.zero)` → `tester.runAsync(db.close)`.

## Out of scope

Light mode, per-area colour editing beyond the eight picks, importing theme
files, syncing themes, and any new package.
