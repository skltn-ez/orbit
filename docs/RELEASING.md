# Releasing from GitHub

`.github/workflows/release.yml` builds the arm64 APK, signs it with the Orbit
key and publishes it as a prerelease. The app's update check picks it up from
there. Shipping from the PC with `scripts/check.ps1` still works and uses the
same key.

## One-time setup (owner, on the PC with the key)

From an up-to-date `main`:

```
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/setup-release-secrets.ps1
```

It reads `android/key.properties` and stores the key as GitHub secrets in an
environment named `release`, which only `main` can use. It prints no secret.

## Each release

1. Merge the ship PR to `main`: pubspec `version:` with a higher `+build`,
   `kAppVersion`, STATUS and LOG.
2. Start the workflow on `main`:

   ```
   gh workflow run release.yml --ref main -f version=0.29.0 -f notes="## What changed ..."
   ```

   With `-f publish=false` it builds, signs and checks the APK but publishes
   nothing. Use that to test the setup.

## What it refuses

- A version that differs from pubspec or `kAppVersion`, is already released,
  is older than the last release, or has a build number that is not higher.
- Empty notes, or notes with an attribution line.
- A failing `flutter analyze` or `flutter test`.
- An APK whose signing certificate is not the one on Sira's phone. Never
  change `ORBIT_CERT_SHA256` to make a build pass: Android would refuse the
  update, and uninstalling Orbit deletes its data.
