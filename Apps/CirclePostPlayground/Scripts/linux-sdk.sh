#!/usr/bin/env bash
# For Linux only: puts the SDK at the commit named in Package.swift into
# Dependencies/ and builds its Rust core as a static library, because the SDK
# publishes that core for Apple systems only. A Mac needs none of this.
# Run it once, and again after a change of the commit. Needs git and Rust.
# CARGO_TARGET_DIR may point anywhere.
set -euo pipefail

[ "$(uname -s)" = "Linux" ] || { echo "Only Linux needs this. On a Mac run swift build." >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
dir="$root/Dependencies/CirclePost-SDK"
commit="$(sed -n 's/^let sdkCommit = "\(.*\)"$/\1/p' "$root/Package.swift")"
[ -n "$commit" ] || { echo "Package.swift names no sdkCommit" >&2; exit 1; }

mkdir -p "$root/Dependencies/lib"
[ -d "$dir/.git" ] || git init -q "$dir"
if [ -n "$(git -C "$dir" status --porcelain)" ]; then
  echo "$dir has local changes. Move them away first." >&2
  exit 1
fi
if [ "$(git -C "$dir" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
  git -C "$dir" fetch -q --depth 1 https://github.com/ThorFuchs/CirclePost-SDK.git "$commit"
  git -C "$dir" checkout -q --detach FETCH_HEAD
fi

export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$dir/rust/target}"
cargo build --locked --release --lib --manifest-path "$dir/rust/circlepost-ffi/Cargo.toml"
# Only the static archive: a shared library next to it would win.
cp "$CARGO_TARGET_DIR/release/libcirclepost_ffi.a" "$root/Dependencies/lib/"
echo "ready: CirclePost-SDK $commit"
