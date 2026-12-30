#!/bin/zsh
# Downloads the pinned official Sparkle release into .build. Nothing is installed.
set -euo pipefail
project_dir="${0:A:h:h}"
version=2.11.1
expected=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
output="$project_dir/.build/toolchains/sparkle-$version"
if [[ -d "$output/Sparkle.framework" && -x "$output/bin/generate_appcast" ]]; then
    print "$output"
    exit 0
fi
mkdir -p "$project_dir/.build/toolchains"
temp_dir="$(mktemp -d "$project_dir/.build/sparkle.XXXXXX")"
trap 'rm -rf "$temp_dir"' EXIT
print -u2 "Downloading Sparkle $version…"
curl --fail --location --silent --show-error --connect-timeout 30 --max-time 300 \
    "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" \
    --output "$temp_dir/sparkle.tar.xz"
actual="$(shasum -a 256 "$temp_dir/sparkle.tar.xz")"
[[ "${actual%% *}" == "$expected" ]] || { print -u2 "Sparkle checksum mismatch"; exit 1; }
mkdir "$temp_dir/sparkle"
tar -xJf "$temp_dir/sparkle.tar.xz" -C "$temp_dir/sparkle"
rm -rf "$output"
mv "$temp_dir/sparkle" "$output"
print "$output"
