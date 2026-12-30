#!/bin/zsh
# Creates the signed update feed for one published Modern ZIP.
# Usage: ./scripts/prepare-appcast.sh dist/CitrusGate-1.0.0-macOS.zip
# Upload the resulting dist/appcast.xml to the same GitHub release as the ZIP.
#
# APPCAST_KEY_FILE and APPCAST_SKIP_RELEASE_CHECK=1 exist for local update tests.
set -euo pipefail
project_dir="${0:A:h:h}"
archive="${1:?Usage: prepare-appcast.sh <CitrusGate-VERSION-macOS.zip>}"
archive="${archive:A}"
[[ -f "$archive" ]] || { print -u2 "Archive not found: $archive"; exit 1; }
sparkle_dir="$("$project_dir/scripts/fetch-sparkle.sh")"
mkdir -p "$project_dir/.build"
work_dir="$(mktemp -d "$project_dir/.build/appcast.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT

ditto -x -k "$archive" "$work_dir/app"
app="$work_dir/app/CitrusGate.app"
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Contents/Info.plist"; }
version="$(info CFBundleShortVersionString)"
build="$(info CFBundleVersion)"
[[ "${archive:t}" == "CitrusGate-$version-macOS.zip" ]] || {
    print -u2 "Archive name does not match app version $version: ${archive:t}"; exit 1; }
[[ "${APPCAST_SKIP_RELEASE_CHECK:-}" == 1 ]] || "$project_dir/scripts/verify-release.sh" "$app"

if [[ -n "${APPCAST_KEY_FILE:-}" ]]; then
    key_flags=(--ed-key-file "$APPCAST_KEY_FILE")
else
    key_flags=(--account citrusgate)
    public_key="$("$sparkle_dir/bin/generate_keys" --account citrusgate -p)"
    [[ "$public_key" == "$(info SUPublicEDKey)" ]] || {
        print -u2 "The keychain's update key does not match SUPublicEDKey in this app."; exit 1; }
fi

mkdir "$work_dir/feed"
cp "$archive" "$work_dir/feed/"
notes="$project_dir/docs/release-$version.md"
[[ -f "$notes" ]] || { print -u2 "Release notes not found: $notes"; exit 1; }
# Players see only the release notes, not the verification record around them.
feed_notes="$work_dir/feed/${archive:t:r}.md"
awk '/^## /{ show = ($0 == "## 正式版更新說明"); next } show' "$notes" > "$feed_notes"
grep -q '[^[:space:]]' "$feed_notes" || { print -u2 "No 「## 正式版更新說明」 section in $notes"; exit 1; }
prefix="${APPCAST_URL_PREFIX:-https://github.com/dspp779/CitrusGate/releases/download/v$version/}"
"$sparkle_dir/bin/generate_appcast" "${key_flags[@]}" --embed-release-notes --maximum-deltas 0 \
    --download-url-prefix "$prefix" --link "https://github.com/dspp779/CitrusGate/releases/latest" \
    "$work_dir/feed"

feed="$work_dir/feed/appcast.xml"
xmllint --noout "$feed"
for expected in "<sparkle:version>$build</sparkle:version>" "$prefix${archive:t}" "sparkle:edSignature="; do
    grep -qF -- "$expected" "$feed" || { print -u2 "Feed is missing: $expected"; exit 1; }
done
output="${APPCAST_OUTPUT:-$project_dir/dist/appcast.xml}"
mkdir -p "${output:h}"
cp "$feed" "$output"
print "Ready: $output (CitrusGate $version, build $build)"
