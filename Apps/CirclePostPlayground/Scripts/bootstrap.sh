#!/usr/bin/env bash
# Only for Linux. The package of the SDK has its Rust core only for Apple
# systems. This fetches the sources of the version in Package.swift into
# Dependencies/ and builds the core as a static library. Run it once, and again
# after a change of the version.
# Needs git and a Rust toolchain. CARGO_TARGET_DIR may point anywhere.
set -euo pipefail
[ "$(uname -s)" = Linux ] || { echo "Nothing to do: on this system SwiftPM loads the SDK." >&2; exit; }

root="$(cd "$(dirname "$0")/.." && pwd)"
deps="$root/Dependencies"
sdk="$deps/CirclePost-SDK"
mkdir -p "$deps/lib"
version="$(sed -n 's/^let sdk: Version = "\(.*\)"$/\1/p' "$root/Package.swift")"

[ -d "$sdk/.git" ] || git init -q "$sdk"
if [ -n "$(git -C "$sdk" status --porcelain)" ]; then
  echo "$sdk has local changes. Move them away first." >&2
  exit 1
fi
git -C "$sdk" fetch -q --depth 1 https://github.com/ThorFuchs/CirclePost-SDK.git "refs/tags/$version"
git -C "$sdk" checkout -q --detach FETCH_HEAD
echo "CirclePost-SDK $version $(git -C "$sdk" rev-parse HEAD)"

rust="$sdk/rust"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$rust/target}"
cargo build --locked --release --lib --manifest-path "$rust/circlepost-ffi/Cargo.toml"
# Only the static archive: a shared library next to it would win.
cp "$CARGO_TARGET_DIR/release/libcirclepost_ffi.a" "$deps/lib/"
echo "ready: $deps"
