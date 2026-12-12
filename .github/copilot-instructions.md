# Copilot instructions for Orbit

Orbit is a personal Flutter Android day tracker. Read `AGENTS.md` first; it is the source of truth.
These are the rules that matter most for cloud agent work:

- Toolchain is pinned: Flutter 3.41.9 / Dart 3.11.5. Never upgrade Flutter or any package, never run
  `flutter pub upgrade`, never edit `pubspec.lock` versions. No new packages.
- Before you finish, `flutter analyze` must print "No issues found!" and the FULL `flutter test` must
  pass. Fix failures; do not skip or delete tests to make them pass.
- Design tokens only: no raw `Color(0x...)`, no hard-coded sizes in `lib/features/`; use
  `context.orbitColors`, `orbitText`, `orbitSpace`, `orbitRadius` and `OrbitSizes`. Bottom sheets open
  only through `showOrbitSheet`.
- Time zone is Asia/Kathmandu. Never call `DateTime.now()` in app code; use the injected app clock
  (`clockProvider` / `orbitNow`).
- No drift schema or migration change unless the task says so (it then needs a migration test).
- Privacy: notes, food names, to-dos and step titles never go into coachContext, logs or network calls.
- Haptics go through `lib/core/haptics.dart` so the Haptics preference can silence them.
- Never read or copy code from Streak or Streak+ (GPL). Specs only.
- Never commit secrets; never touch `android/key.properties` or signing files.
- Keep changes scoped to the issue. Small, focused commits with conventional messages.
- Do not edit `docs/LOG.md` or `docs/STATUS.md`, version numbers, or release files; the orchestrator
  does that.
- Write a short PR description: what changed, how it was tested, and any assumption you made.
