#!/usr/bin/env bash
# Fetches the SDK and the server at the commits in pins.json into Dependencies/
# and builds the Rust core of the SDK as a static library for this computer.
# Run it once, and again after a change of pins.json. Linux and macOS.
# Needs git, python3 and a Rust toolchain. A toolchain of rustup goes first: the
# standard library of Homebrew's Rust is built for the macOS it runs on, and the
# app would then not start on an older one. CARGO_TARGET_DIR may point anywhere.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
deps="$root/Dependencies"
mkdir -p "$deps/lib"

fetch() {
  local name="$1" commit dir="$deps/$1"
  commit="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$root/pins.json" "$name")"
  [ -d "$dir/.git" ] || git init -q "$dir"
  if [ -n "$(git -C "$dir" status --porcelain)" ]; then
    echo "$dir has local changes. Move them away first." >&2
    exit 1
  fi
  if [ "$(git -C "$dir" rev-parse -q --verify HEAD || true)" != "$commit" ]; then
    git -C "$dir" fetch -q --depth 1 "https://github.com/ThorFuchs/$name.git" "$commit"
    git -C "$dir" checkout -q --detach FETCH_HEAD
  fi
  echo "$name $commit"
}

fetch CirclePost-SDK
fetch CirclePost-Server

rust="$deps/CirclePost-SDK/rust"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$rust/target}"
rustup="$(command -v rustup || echo "$HOME/.cargo/bin/rustup")"
if [ -x "$rustup" ] && cargo_path="$("$rustup" which cargo 2>/dev/null)"; then
  PATH="$(dirname "$cargo_path"):$PATH"
fi
echo "cargo: $(command -v cargo)"
# The minimum of Package.swift.
export MACOSX_DEPLOYMENT_TARGET=15.0
cargo build --locked --release --lib --manifest-path "$rust/circlepost-ffi/Cargo.toml"
# Only the static archive: a shared library next to it would win.
cp "$CARGO_TARGET_DIR/release/libcirclepost_ffi.a" "$deps/lib/"
echo "ready: $deps"
