# Phase 7 — consistency audit

Every screen Orbit ships, measured against `docs/design/DESIGN-SYSTEM.md` and
the token extensions (`OrbitColors` / `OrbitText` / `OrbitSpace` /
`OrbitRadius`). Columns are the seven things a user feels as "one app":

1. **Title style** — how the screen names itself.
2. **Page padding** — the inset around the whole screen body.
3. **Card radius** — the rounding of neutral cards / rows.
4. **Section spacing** — the gap between two sections.
5. **Empty state** — the wording and how it is drawn.
6. **Header layout** — what sits on the title line.
7. **Icon set** — Lucide stroke only.

`space-4` = 16, `space-5` = 20, `space-6` = 24, `radius-sm` = 14,
`radius-md` = 20, `radius-lg` = 28 (`docs/design/tokens.json`).

## Canonical rules (what the table below is judged against)

| Aspect | Rule |
| --- | --- |
| Title style | `text.screenTitle` in `colors.ink`. Never `copyWith(fontSize:)`. |
| Page padding | Tabs: `horizontal space-5`, `top space-4`, bottom = `EmptyTabScaffold.navBarReserve`. Pushed screens: `horizontal space-5`, `vertical space-4`. |
| Card radius | `radius-md` for cards/rows/sheets, `radius-lg` for the hero block and for big cards (`Block`, wallet budget card, summary card). |
| Section spacing | `space-4` between sections, `space-3` between cards/rows inside a section. |
| Empty state | One line, `text.body` in `colors.muted`, saying what to do next. A whole-list empty state is centred with `space-6` vertical padding; an inline notice under a section header sits left-aligned with the same style. |
| Header layout | Tabs: `Row` with title left + trailing action. Pushed screens: back `IconButton(arrowLeft)` + title, in the same `Row`. Settings-family screens keep a themed `AppBar` (same title style) because they are long forms. |
| Icon set | Lucide only (`lucide_icons`), 18–20 px, 2 px stroke. No Material `Icons.*` in `lib/`. |

## Screen by screen

| Screen | Title style | Page padding | Card radius | Section spacing | Empty state | Header layout | Icon set |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Today | screenTitle/ink | h space-5, t space-4, navBarReserve | radius-md | space-3 rows, space-4 sections | "No habits yet — add your first one to start your day." + CTA button (body/muted, left) | Row: title + settings gear | Lucide |
| Plan | screenTitle/ink | h space-5, t space-4, navBarReserve | radius-md (day card), radius-lg (segment track) | space-3 | "No classes or sessions yet." (rowTitle) + body + CTA; week column note "Nothing planned" (body/muted) | Row: title, then SegmentedSelector | Lucide |
| Fuel | screenTitle/ink | h space-5, t space-4, navBarReserve | radius-md | space-4 sections, space-2 rows | "No food logged for this day." (body/muted, centred, space-6) | Row: title, then day stepper | Lucide |
| Wallet | screenTitle/ink | h space-5, t space-4, navBarReserve | radius-md, radius-lg hero | space-4 sections, space-2 rows | "No transactions yet this month." (body/muted, centred, space-6) | Row: title + overflow menu, then month stepper | Lucide |
| Insights | screenTitle/ink | h space-5, t space-4, navBarReserve | radius-lg blocks | space-3 cards, space-4 sections | per-card caption ("No habits yet. Tap to add your first.") inside the block | Title alone, then SegmentedSelector | Lucide |
| Habit detail | screenTitle/ink | h space-5, v space-4 | — (stats + heatmap) | space-6 before the heatmap | "Habit not found" (body/muted, centred) | Row: back + title + overflow menu | Lucide |
| Habit form (new/edit) | screenTitle/ink | h space-5, v space-4 | radius-md | space-4 | — | Row: close/back + title + Save | Lucide |
| Habit log sheet | rowTitle (sheet) | h space-5, t space-4, bottom viewInsets + space-5 | radius-md | space-4 | — | Sheet name + day caption | Lucide |
| Manage habits | screenTitle/ink | h space-5, v space-4 | radius-md | space-4 | "No habits yet." (body/muted, inline) | Row: back + title | Lucide |
| Weight | screenTitle/ink | h space-5, v space-4 | radius-md | space-4 | "No weigh-ins in this range." (centred, space-6); "No weigh-ins yet — log your first from the Fuel tab." (inline) | Row: back + title + range chips | Lucide |
| Wallet manage | screenTitle/ink (AppBar) | h space-5, v space-4 | radius-md, radius-sm fields | space-5 section headers | "No budget set…" per section | AppBar + back | Lucide |
| What Coach sees | screenTitle/ink | h space-5, v space-4 | radius-md | space-4 | — | Row: back + title | Lucide |
| Coach | screenTitle/ink | header h space-2; body h space-5 | radius-md bubbles | space-2 turns | "No key saved" card with a CTA | Row: back + title + menu | Lucide |
| Settings | screenTitle/ink (AppBar) | h space-5, v space-4 | radius-md | space-4 | — | AppBar + back | Lucide |
| Coach settings | screenTitle/ink (AppBar and in-body) | h space-5, v space-4 | radius-md | space-4 | "No free models found right now." (snackbar) | AppBar + back | Lucide |
| About | screenTitle/ink (AppBar) | h space-5, v space-4 | radius-md | space-4 | — | AppBar + back | Lucide |

"AppBar" screens are the settings family: they keep a themed `AppBar` (ground
fill, ink foreground) with the same title style and the same page padding as
every other pushed screen, so only the chrome differs, not the typography or
the rhythm.

## Deviations found and fixed

| Where | Deviation | Fix |
| --- | --- | --- |
| `settings_screen.dart`, `about_screen.dart`, `coach_settings_screen.dart` | `screenTitle.copyWith(fontSize: 22)` — a hand-rolled title size that broke the type scale | dropped the override; title is the token `screenTitle` in `ink` |
| `wallet_manage_screen.dart` | AppBar title used `rowTitle` while every other screen titles itself with `screenTitle` | `screenTitle` |
| `settings` / `about` / `coach settings` / `wallet manage` | `EdgeInsets.all(space-5)` page padding (20 all round) vs `h space-5, v space-4` everywhere else | `EdgeInsets.symmetric(horizontal: space5, vertical: space4)` |
| `fuel_screen.dart` | `EdgeInsets.only(bottom: 6)` — raw pixel baseline nudge | `space.space1` |
| `habit_detail_screen.dart`, `wallet_manage_screen.dart` | `EdgeInsets.all(24)` / `EdgeInsets.all(16)` loading paddings | `space.space4` (and no needless `const` on the spinner) |
| `wallet_manage_screen.dart` | `BorderRadius.circular(12)` ×3 and `circular(8)` ×4 — raw radii in dialogs | `radius-sm` for text fields, `radius-sm / 2` for the small icon tiles |
| `habit_log_sheet.dart` | `BorderRadius.circular(14)` — the token value written out by hand | `radius-sm` |
| `weight_sheet.dart` | `heroNumber.copyWith(fontSize: 32)` ×2 — a size that exists nowhere in the scale | plain `heroNumber` (and its `muted` hint) |
| `plan_week_view.dart` | empty note used `caption`, every other empty state uses `body` | `body` in `muted` |
| 5 hand-rolled progress bars (Today, Fuel, Wallet budgets, `Block`, Coach cards) | different heights (6/6/8), radii (4/8/round/radius-sm) and fills | all go through `AnimatedProgressBar` (one 6 px bar, `radius-round` default, `radius-sm` on colour blocks) |
| `lib/features/**` | no `Color(0x…)`, no `withOpacity`, no Material `Icons.*` | already clean — verified by grep |

## Notes (intentionally left alone)

- **Empty-state wording** varies in how much it says what to do next: Fuel,
  Wallet and Weight state the fact ("No transactions yet this month."), Today,
  Plan and the Insights cards add the next step. The design system asks for the
  next step; rewriting those three is a copy task, not an alignment one, so it
  is listed here for the owner rather than changed silently.
- `Plan`'s day card uses `rowTitle` for its empty heading and `body` for the
  explanation — that is the "empty card" pattern (heading + one line + CTA),
  not a list empty state.
- `donut_chart.dart` (`core/`) keeps an internal `circular(12)`: it is a
  drawing primitive, not a feature surface.
- Icon sizes stay at the design system's 18–20 px (and the 36 px category
  tiles / 6 px bars that go with them) — those are component-internal
  constants, not tokens, and they were already uniform across screens.
- `Coach` uses a tighter header inset (`space-2`) so the back arrow lines up
  with the chat bubbles on a 360 dp phone — deliberate, documented in
  `docs/LOG.md` (Coach polish).
