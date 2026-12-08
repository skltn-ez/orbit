# Orbit

**Every part of your life owns a colour.** Orbit is a personal day tracker —
habits, food, training, money, plans and an AI coach — built from bold colour
blocks on a near-black ground. Design system: `docs/design/` ("Blocks").

Phase 0 ships the app shell only: five tabs with honest empty states, the
Orbit design system, a drift database foundation and navigation. Features
land per `docs/ROADMAP.md`.

## Stack

- Flutter 3.41.9 (pinned — do not upgrade) / Dart 3.11.5
- Riverpod — state
- drift (SQLite) via drift_flutter — local database, schema-versioned with
  migration tests
- go_router — navigation (StatefulShellRoute tabs + pushed pages)
- Plus Jakarta Sans — bundled offline as asset fonts

## Develop

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # drift codegen
flutter analyze
flutter test
flutter run            # debug build
```

## Release

```sh
flutter build apk --release --split-per-abi
adb install -r build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
```

Release signing reads `android/key.properties` (gitignored) pointing to the
Orbit keystore outside the repo. Debug builds use the debug key.

## Credits

- **Create new disclosure** — Today's "Create new" pill (`lib/core/widgets/create_menu.dart`)
  ports the behaviour of Watermelon UI's Create New disclosure (MIT, Copyright
  (c) 2025-present Watermelon Contributors). See `THIRD_PARTY_NOTICES.md` for the
  full licence text.
- **Plus Jakarta Sans** (bundled in `assets/fonts/`) — Copyright 2020 The
  Plus Jakarta Sans Project Authors, licensed under the SIL Open Font
  License 1.1 (`assets/fonts/OFL.txt`).
- Orbit's concept is inspired by **Streak by InlitX** — inspiration only; no
  code or assets are copied (Streak is GPL). See the About screen in-app.
