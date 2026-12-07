# Orbit — session log

Append-only, newest first. One entry per working session.

Template:

```
## YYYY-MM-DD — <agent/model> — <branch>
- Task: …
- Changed: … (files/areas)
- Commits: <hashes>
- Checks: analyze ✅/❌ · tests N passed · build ✅/❌ · installed ✅/❌
- Notes / assumptions / left undone: …
```

## 2026-12-07 — Devin — main (phase/1-data merged)

- Task: Phase 1 — data foundation.
- Changed: docs/phase1/SPEC.md; lib/core/db (schema v2, migration, seeds); lib/core/time (KathmanduDay, Clock); lib/core/money (Paisa); lib/features/{habits,fuel,wallet,profile}/data repositories; tests (migration, constraints, time, money, repos); version 0.2.0+3.
- Commits: 428d989, 15966d9, 9b6372e, 8eea682, eeb0ff9, d814662 (merge bbdeaf0)
- Checks: analyze ✅ · tests 79 passed · build ✅ · installed ✅ (adb install -r, Success)
- Notes / assumptions / left undone: Streak+ allows multiple weigh-ins/day; Orbit stores one/day (importer would store daily mean — no importer built). Category seed icons chosen by agent. PR had no CI; merged on clean state.

## 2026-12-07 — Devin — main (phase/0.1 fixes, no branch)

- Task: Phase 0.1 — fix NavBar drag-to-preview inversion + add font licence.
- Changed: lib/app/shell*.dart, lib/core/widgets/nav_bar.dart, router (preload branches, navigatorContainerBuilder), OrbitApp(router:) test override; assets/fonts/OFL.txt; README credits; NavBar + shell tests; version 0.1.1+2.
- Commits: 19711bc, 1fc9945, 5a737bc (plus 4f222fb MIT license by owner)
- Checks: analyze ✅ · tests 28 passed · build ✅ · installed ✅
- Notes / assumptions / left undone: root cause = old code used accumulated swipe delta with wrong sign instead of absolute finger position; preview needed StatefulShellBranch preload:true. Haptics depend on phone touch-vibration setting.

## 2026-12-07 — Devin — main

- Task: Phase 0 — scaffold Orbit (com.sira.orbit, android only).
- Changed: full app scaffold; theme ThemeExtensions from tokens.json; drift scaffold schemaVersion 1; core widgets (Block, OrbitCard, SegmentedSelector+SegmentPager, AddFab, NavBar); 5-tab shell with honest empty screens; Settings/About; AGENTS.md, ROADMAP, README; release signing via key.properties; version 0.1.0+1.
- Commits: bd01f8d, 42f42d1, b0e17f5, f8d268c, 5b1b01b, 4ce3471, c9edd9b, ffc0d24
- Checks: analyze ✅ · tests 22 passed · build ✅ · installed ❌ (no device attached at the time)
- Notes / assumptions / left undone: orbit.jks regenerated (old password unknown; old file kept as orbit.jks.old); release signing fails closed without key.properties; FABs show "coming later" snackbars; no fake data.
