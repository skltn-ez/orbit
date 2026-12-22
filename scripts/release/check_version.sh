#!/usr/bin/env bash
# Refuses a release whose version, build number or notes are not ready.
# Reads VERSION, NOTES and PUBLISH ("true"/"false") from the environment.
set -euo pipefail
cd "$(dirname "$0")/../.."

fail() { echo "::error::$1"; exit 1; }

full="$(sed -nE 's/^version:[[:space:]]*([0-9]+\.[0-9]+\.[0-9]+\+[0-9]+)[[:space:]]*$/\1/p' pubspec.yaml)"
[ -n "$full" ] || fail "could not read x.y.z+build from pubspec.yaml"
app="$(sed -nE "s/.*kAppVersion[[:space:]]*=[[:space:]]*'([0-9.]+)'.*/\1/p" lib/core/app_version.dart)"

[ "${full%+*}" = "$VERSION" ] || fail "asked for $VERSION but pubspec.yaml says ${full%+*}"
[ "$app" = "$VERSION" ] || fail "kAppVersion is '$app', expected $VERSION"

if [ "$PUBLISH" != "true" ]; then
  echo "Test build of $full, nothing will be published."
  exit 0
fi

[ -n "${NOTES//[[:space:]]/}" ] || fail "release notes are empty"
if printf '%s\n' "$NOTES" | grep -qiE 'co-authored-by|generated (with|by) '; then
  fail "release notes contain an attribution line (AGENTS.md, Commit identity)"
fi

if git rev-parse --verify --quiet "refs/tags/v$VERSION" >/dev/null; then
  fail "v$VERSION is already released, bump the version first"
fi

# Android refuses an update whose build number is not higher.
last="$(git tag --list 'v[0-9]*' --sort=-v:refname | head -n 1)"
[ -n "$last" ] || fail "no release tags in this clone, cannot compare versions"
last_build="$(git show "$last:pubspec.yaml" | sed -nE 's/^version:.*\+([0-9]+)[[:space:]]*$/\1/p')"
newest="$(printf '%s\n' "${last#v}" "$VERSION" | sort -V | tail -n 1)"
[ "$newest" = "$VERSION" ] || fail "$VERSION is not newer than $last"
[ "${full#*+}" -gt "$last_build" ] || fail "build ${full#*+} must be higher than $last_build ($last)"
echo "Ready to release $full (previous: $last)."
