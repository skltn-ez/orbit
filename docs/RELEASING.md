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
  update, and uninstalling Orbit deletes its data. The one exception is below.

## Orbit Dev on the phone

The `dev-apk` workflow (started by hand on `main`) publishes "Orbit Dev", a
test build with its own app id and data that installs next to the real app.
Its tag starts with `orbit-dev-`, which the update check ignores. Each build
has a new throwaway key, so uninstall the previous Orbit Dev first (never
the real Orbit).

## If the key is lost

A new key cannot update the installed app, so this costs one uninstall and
restore. Keep Orbit installed until step 5.

1. Owner, on the PC: `scripts/new-signing-key.ps1`. It stops if any drive
   still has the old key, otherwise creates a new one, stores it on GitHub
   and prints the certificate SHA-256. Keep a copy off the PC.
2. Put that SHA-256 in `ORBIT_CERT_SHA256` in `release.yml`, record it in
   `docs/DECISIONS.md`, then run the release workflow with `publish=false`.
3. In Orbit: Settings, Backup, Back up now. Save it off the phone too.
4. Install Orbit Dev, do not allow calendar access, restore that file and
   compare it with the real app.
5. Only when it all matches, and with the owner's go-ahead: publish the
   release, take a last backup and check it in Orbit Dev, uninstall Orbit,
   install the release, restore.

Not in a backup: the Coach key, Android permissions and the auto-backup
folder choice.
