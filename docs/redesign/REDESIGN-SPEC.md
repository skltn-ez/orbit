# Orbit redesign spec (v0.19 to v0.25)

Source of truth for the Dec 2026 redesign. Mockups: `docs/design/redesign/` (HTML, values only, see its README). Where this file and a mockup disagree, this file wins. Written in our own words; never consult Streak or Streak+ source.

## 1. Look

Dark only. Font Plus Jakarta Sans. Icons lucide_icons (stroke). No emoji.

### Mono palette (new `OrbitPalette`, the new default theme)
| Token | Value | Use |
|---|---|---|
| bg | #121214 | screen |
| surface | #1E1E22 | every card, tile, input row (ONE card style, no borders) |
| surface2 | #26262B | inner tiles, segmented track, chips on cards |
| line | #2A2A30 | separators, input borders, empty strip cells |
| nav | #1B1B1F + 1px #26262B | nav pill |
| sheet | #17171A, top border #26262B | bottom sheets |
| text | #F4F4F5 | primary |
| text2 | #A1A1AA | secondary |
| text3 | #8B8B93 | hints, labels, axis (never darker: contrast) |
| disabled | #52525B | |
| accent | #F4F4F5, on-accent #141416 | FAB, selected segments, primary buttons |
| done | user setting, default #F4F4F5; Mint #7EE0B5, Amber #F5C26B, Sky #8CC8FF | done ticks, done strip cells, rings, streak flame ONLY. Partial = done at 45% alpha |
| alert | #FF8A7A | over budget, destructive. Nothing else |

No area colours in Mono (Fuel/Wallet/Plan icons are text colour). Existing themes (Blocks, Catppuccin Mocha, Tokyo Night, Nord, Gruvbox, custom) stay selectable in Appearance unless Sira decides otherwise; they keep their area colours.

### Shape
- `RoundedSuperellipseBorder` for cards and tiles (macOS-like squircle). Radii: hero 12, card 10, icon tile 6-8, chip 8, segmented track 9 / segment 6, FAB 12, speed-dial buttons 12, sheet top 16, nav pill 28 (item 22).
- Appearance "Corners: Tight / Soft". Tight = values above. Soft = about 1.6x.
- Min touch target 48dp everywhere (visual can be 44, pad the hit area).

### Type
Tab title 34/800 (-0.8). Compact header title 28. Pushed page title 26/800. Sheet title 22/800. Section 18/800. Card title 15-16/700. Body 13-14/500-600. Labels 12/700. Small 11/700.

## 2. Today
- Header (sticky): row 1 = date (left) + Focus, Notes, Settings buttons (48 round, surface). Row 2 = "Today" 34. On scroll (>40px) it collapses to one row: "Today" 28 + the same buttons, over a floating blur (backdrop blur + gradient fade, no box, no count pill).
- Nav: floating pill, 5 tabs with labels. On scroll it shrinks to an icon-only pill (~236 wide). Drive both from one collapse value (NotificationListener<ScrollNotification> → provider), AnimatedContainer, 250ms.
- Hero: "Habits today x of y", streak line, ring. All done: hero flips to done-colour background, "All done", check disc. New user (no habits): welcome card plus dashed "Add your first habit" card.
- Glance cards Fuel and Wallet (2 columns).
- Habits: header with one Week/Month/Year switch for all cards. Card = icon tile, name, flame + streak · schedule, round flame tick button (48). Thin dash strip: Week 7 dashes, Month 30, Year 12. Today has a 1.5px ring. Tap a dash (week view) → inline row "Tue 8 Dec · Done" with Mark done / Undo (respects the existing "open past days" rule) and close.
- Ticking shows a snackbar "Morning Run done · Undo" for 4 s, placed left of the FAB.
- To-dos card: up to 3 open to-dos with checkboxes, "n left · See all".
- Paused (n) collapsed group stays.
- FAB + speed dial (icon-only 52px squares, scrim with blur): up column Plan entry, To-do, Habit; left row Fuel, Weight, Expense; Note on the diagonal. Labels show on the first 3 opens and on long-press after that.

## 3. Other tabs (restyle, same data)
- Plan: week strip, Next up card with countdown ring, day timeline with NOW line (past items faded), Day/Week toggle.
- Fuel: kcal hero with ring and macros, 7-day strip, weight card with sparkline → weight history (30/90/All, 7-day average line), meal cards with dashed Add.
- Wallet: month switcher, Spent hero with daily bars and "over" in alert, Income/Net tiles, donut in grey shades, budget, transactions. Big amounts shrink: >9 chars 32, >12 chars 28 (lakh grouping).
- Insights: Ask Coach button, habit filter chips, year heatmap, 2x2 stats, consistency, weekday bars, "This week across Orbit", What Coach sees.
- Sheets (all via `showOrbitSheet`, white CTA): Log food (recent chips, meal segment, kcal, optional macros), Add transaction (Expense/Income, big amount, category chips, note, date), Add to plan (Weekly/One-off, kind chips, weekdays or date, times, location, semester), Log weight (±0.1 steppers, yesterday + 7-day avg, one entry per day), New/Edit habit (name, icon grid, Yes-No/Count/Steps, schedule Daily/Weekdays/Custom/Weekly, Done by Focus toggle, edit mode adds Pause/Archive).
- Habit detail: tiles (current, best, 30-day %, strength), month calendar (tap a day), notes on this habit, Pause/Archive.

## 4. Settings
- Hub: Orbit card (version, Check now), groups App (Appearance, Preferences), Areas (Habits, Plan, Fuel, Wallet), Coach (key/model, What Coach sees), Data (Backup, About).
- Appearance: live preview, theme list, Done colour, Corners.
- Preferences (Off/On segmented rows): week starts, tick effect, haptics, completed last, only today's, show paused group, view switcher, shrink nav on scroll, check for updates. Anything that needs new logic beyond a flag is a CUT LINE item: build last, Sira may drop it.

## 5. Coach
- Header: back, "Coach", "Numbers and names only", What Coach sees, New chat.
- New chat: intro + 4 starter questions. Chat: user bubbles white, Coach text with bold/bullets, cards, Copy/Retry, follow-up chips over the composer.
- States: no key (card + "Open Coach settings"), offline/error inline with Retry (question kept).
- Cards with parameters (our own "GenUI"): the model may emit `[[card:<id> key=value ...]]`, max 2 per reply. The app parses, validates against a registry (id, allowed keys, types, ranges, habit names must exist), drops anything invalid, computes ALL numbers with the local engines and renders natively. The model never supplies data points. First set: `habit_whatif habit=<name> days=<2-7> weeks=<4-12> schedule=<keep|change>`, `weight_trend days=<30|90>`, `budget_projection`, `focus_vs_goal`. Card controls recompute locally without a new Coach call. Old parameterless ids keep working.

## 6. Notes (schema v8)
List with search, filters All/Pinned/Habits/Days, groups Pinned/Today/This week, tags to a habit or a day, FAB. "Notes stay on this phone. Coach never sees them." Notes never enter coachContext, logs or analytics. Backups include them.

## 7. Focus (schema v8)
Timer (15/25/45/60 + custom), Pomodoro (25/5 x4), Flowtime (counts up). Pick a habit; "Tick <habit> when done" after N min. Running state with Stop/Pause, rounds. Stats: tiles, focus streak, Week/Month/Year bars, by habit, heatmap. Time is kept from start timestamps (survives app kill). Background alarm: Sira's decision pending (recommended: small native Kotlin AlarmManager + notification, no package). Focus minutes and habit names may enter coachContext.

## 8. Schema v8 (ONE migration, built and shipped first by Devin)
- `habits.icon` TEXT NULL (lucide name), `habits.focus_minutes` INTEGER NULL (Done by Focus).
- `notes`: id, created_at, updated_at (UTC ms), title, body, pinned INT, habit_id NULL FK, day_key TEXT NULL.
- `focus_sessions`: id, started_at, ended_at NULL, planned_min, mode TEXT, habit_id NULL FK, completed INT.
- Settings keys in `app_settings`: done_colour, corners, menu_label_opens, and the Preferences flags.
- Migration test with real v7 data, restore of a v7 backup into v8, on-device data check. Tables can sit unused until their phase.

## 9. V2 changes (owner, 12 Dec; mockups v2)

Changed boards: Main, Plan, PlanCal, Wallet, WalletMenu, NoteEditor, NoteEditorFilled, Prefs, Settings,
SheetHabit, SheetHabitEdit, SheetFood, Fuel.

### 9.1 Today collapse + nav (fix/today-collapse)
- Header follows the scroll continuously, never snaps: pinned SliverPersistentHeader, maxExtent =
  statusBar + 120, minExtent = statusBar + 64, t = shrinkOffset / (max - min) clamped 0..1. Lerp: title
  34 -> 28, date opacity 1 -> 0 (gone by t = 0.5), header buttons 48 -> 44, top padding 40 -> 16. No
  floating, no snap, no animateTo/jumpTo on any threshold.
- Floating blur from y = 0 (behind the status bar) to 36px below the header: ClipRect + BackdropFilter
  blur 12*t, bg at alpha 0.92*t fading to 0, ShaderMask gradient on the bottom edge. No box, no border.
  Nothing readable behind the status bar.
- Nav pill: compact when offset > 56 while scrolling down; expands when scrolling up > 12px or offset < 24.
  Applies on every tab (the shell listens for the outermost vertical scroll only; horizontal strips
  like the Plan day strip are ignored, and switching tabs resets to expanded). Width 350 -> 236 and
  height over 280ms easeOutCubic; labels fade first (AnimatedOpacity 120ms +
  AnimatedSize). Selected indicator slides, never jumps. Compact: height 52, padding 6, item 40x40,
  radius 20, icons 22; the selected circle fits inside the pill. `prefs.shrinkNav` Off keeps the full pill.
- Habit card: dash row keeps a 24px tap target, no visible height; 12 above the strip, 14 padding below.
- disableAnimations: jump to end states.

### 9.2 Today compact top + quote (feat/today-quote)
- Hero padding 14/16, count 28, ring 58. Glance cards padding 12, icon tile 28, value 17. Next up one
  line (title · time · place), padding 10/12.
- Quote under Next up: one line, no author, 2px left rule #3A3A42, text 13/600 #D4D4D8, ellipsis. Tap
  shows the next quote; min tap height 48dp. Bundled list `lib/core/data/quotes.dart` (short, about 40
  chars or less), rotated by day. No network, no package. Hidden for new users (empty state).
- Preferences flag "Quotes", default On.

### 9.3 Plan day strip + month calendar (feat/plan-strip)
- Horizontally scrolling strip of about 6 weeks around today replaces the 7-day grid and arrows: 46px
  chips, snap to centre, scrolled to the selected day on open. Tap selects.
- Tapping the selected chip again, or the month label (with chevron), opens the month calendar sheet:
  month arrows, dots on days with items, ring on today, "Jump to today".
- Tapping a calendar date shows a preview card under the grid (day title, item count, each item's time /
  title / kind / place, or "Nothing planned. A free day."); the tapped date gets a ring; "Open this day"
  selects it, closes the sheet and scrolls the strip to it. Boards: Plan, PlanCal.

### 9.4 Wallet FAB (feat/wallet-fab)
- + opens two icon-only 56x56 buttons (radius 12) over a blurred scrim: Expense (arrow-up-right) above
  the FAB, Income (arrow-down-left) left of it. Semantics "Add expense" / "Add income". + rotates to x;
  scrim tap closes.
- Each opens the Add transaction sheet with its type preset: header "Add expense" / "Add income" with
  the icon, small "Switch to income/expense" button, category chips follow the type, validation unchanged.
- Today speed dial's Expense opens the same sheet preset to expense. Boards: Wallet, WalletMenu.

### 9.5 Notes editor (fix/notes-editor)
- Full-screen pushed editor route for new and existing notes (no bottom sheet); list tap opens it.
- Top bar: Back; pin toggle (44 square, surface, filled when pinned); "Save" pill (accent / on-accent,
  check icon, h44, r12); existing notes get an overflow with Delete (confirm, alert colour).
- Body borderless: Title 28/800 placeholder "Title" (text3), autofocus on new; Note 15/500 multiline
  placeholder "Note". "+ List item" adds "- [ ] text" / "- [x] text" lines rendered as tappable
  checkboxes; Enter on a list line continues the list, Enter on an empty one ends it.
- Tag chips under the body only when set. Toolbar above the keyboard (viewInsets; above the safe area
  when closed): List item, Tag habit, Tag day (default today); 44px icon buttons, surface, r10.
- Save pill and Back save when title or body is non-empty; empty new note discarded silently; "Note
  saved" snackbar only from the pill.
- List cards show a checklist count ("2/4"); the privacy line is fully visible.
- No schema beyond v8. Notes never enter coachContext, logs or OpenRouter. Backups include them.
  Boards: NoteEditor, NoteEditorFilled.
