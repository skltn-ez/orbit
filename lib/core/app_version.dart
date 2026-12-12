/// The running app version as `x.y.z` (no `+build`, no `v` prefix).
///
/// This must match the `version:` line in `pubspec.yaml` without its
/// `+build` suffix. `scripts/check.ps1` fails when the two differ.
/// Bump this constant whenever the pubspec version changes.
const kAppVersion = '0.24.0';
