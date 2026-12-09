# Orbit

**Every part of your life owns a colour.** Orbit is a personal day tracker (habits, food, training, money, plans and an AI coach) built from bold colour blocks on a near-black ground. The design is called *Blocks*.

Reference screens: https://claude.ai/artifact/HeaKsMqcgwrDjhkkuD8fJK

## Principles
1. **Colour = ownership.** Lilac `habit` is habits and the coach; yellow `food` is Fuel; green `money` is Wallet; blue `train` is training, classes and calendar events. A colour never appears outside its area (except the shared lilac selection pill). `alert` coral only for over-budget, over-target and destructive actions.
2. **One hero per screen.** Each tab opens with one large colour block holding its key number (calories left, budget left, streak). Everything else is neutral `surface` cards.
3. **Numbers first.** Big numbers in `hero-number`/`block-number`; the label above in `label`, the explanation below in `caption`. Digits always, NPR with Nepali grouping (1,25,000).
4. **Dark only (v1).** Ground `ground`, cards `surface`. Text on blocks is always `on-block`, never white.
5. **Calm motion.** 200–250 ms, standard ease; selection pills slide; nothing bounces. Respect reduce-motion (instant).

## Foundations
- **Type:** Plus Jakarta Sans (Google Fonts) only. Screen titles `screen-title` (800), hero numbers `hero-number`, row titles `row-title`, body `body`, labels `label` (700), captions `caption`. Never below 11px.
- **Spacing:** screen padding `space-5` (20px); sections `space-4` apart; blocks and cards `space-3` apart; card padding `space-4`.
- **Radius:** blocks and nav `radius-lg` (28); cards, pills, bubbles, FAB `radius-md` (20); list cards/rows on Today `radius-row` (22); icon tiles `radius-sm` (14); composer `radius-round`.
- **Icons:** Lucide-style stroke icons, 2px stroke, 20–24px. On blocks they use `on-block`. No emoji, no filled icons.
- **Contrast:** `ink` and `muted` pass 4.5:1 on `ground` and `surface`; `on-block` passes on every block colour. Never put `muted` on a block.

## Components
- **Block:** colour card (`radius-lg`, padding 16–18): label row (label + icon) on top, big number at the bottom, caption under it. Optional progress bar: track `block-track`, fill `on-block`. Bento grid of 2 columns, gap `space-3`; heroes span 2 columns.
- **Card:** neutral `surface`, `radius-md` (`radius-row` 22 for list cards like the To-dos card and habit rows on Today), padding `space-4`.
- **SegmentedSelector:** track `surface`, `radius-md`, 5px inset; selected pill in the area's colour with `on-block` text, others `muted`. Every tab with segments uses it, synced with swipe (pages slide, pill follows).
- **NavBar:** floating, 68px tall, 16px from the sides and bottom, `surface-nav` fill with a `hairline` border, `radius-lg`. Five tabs: Today · Plan · Fuel · Wallet · Insights. Active tab: `habit` pill with `on-block` icon and label; inactive `muted`. Press-and-drag previews tabs live.
- **AddFab:** 58px rounded square (`radius-md`) in the current area's colour, `on-block` plus icon, 20px from the right edge, just above the nav bar. One per screen at most; icon-only with an accessibility label.
- **HabitRow / timeline slot:** colour block per item in its owner colour, title `row-title` 800, caption under it.
- **Chat:** user bubble `habit` with `on-block` text (corner 6 at bottom-right), coach bubble `surface` with `ink` text (corner 6 at bottom-left). Composer: 52px pill `surface`, `radius-round`, send button inside (40px `habit` circle).
- **Heatmap:** 26 weeks × 7 days, gap `space-1`, cells `hairline` (none) → `habit-low` → `habit-mid` → `habit`.

## Content
Short, warm, direct. Sentence case. Labels are nouns ("Budget left", "Calories left"); buttons are verbs ("Mark today done", "Log food"). Empty states say what to do next in one line. Unlogged is never shown as zero.

## For developers (Flutter)
Expose tokens as a `ThemeExtension` (`OrbitColors`, `OrbitText`, `OrbitSpace`, `OrbitRadius`); no hard-coded colours or sizes in features. Area colour is passed into shared components (Block, AddFab, SegmentedSelector) rather than duplicated.
