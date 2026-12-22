#!/usr/bin/env bash
# Checks that the built arm64 APK can update the installed Orbit.
# Usage: check_apk.sh <expected certificate SHA-256> [apk]
set -euo pipefail
cd "$(dirname "$0")/../.."

want_cert="$1"
apk="${2:-build/app/outputs/flutter-apk/app-arm64-v8a-release.apk}"
fail() { echo "::error::$1"; exit 1; }

sdk="${ANDROID_HOME:-}"
if [ -n "$sdk" ]; then
  PATH="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1):$PATH"
fi

full="$(sed -nE 's/^version:[[:space:]]*([0-9.]+\+[0-9]+)[[:space:]]*$/\1/p' pubspec.yaml)"
want="package: name='com.sira.orbit' versionCode='$((2000 + ${full#*+}))' versionName='${full%+*}'"
got="$(aapt dump badging "$apk" | sed -n 1p)"
case "$got" in
  "$want"*) echo "$want" ;;
  *) fail "expected $want but the APK says $got" ;;
esac

certs="$(apksigner verify --print-certs "$apk" | sed -nE 's/.*certificate SHA-256 digest: ([0-9a-f]+).*/\1/p' | sort -u)"
[ "$certs" = "$want_cert" ] || fail "wrong signing certificate: ${certs:-none}, expected $want_cert"
echo "Signed with the expected certificate."
