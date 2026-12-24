#!/usr/bin/env bash
# Builds CirclePost Playground as a double-clickable app with an ad-hoc
# signature, for this Mac only: not notarized, not for distribution.
# Run bootstrap.sh first.
#
#   Scripts/build-app.sh [output directory]   # default: build/
#
# Build and signature happen on the system volume, because codesign refuses
# bundles on exFAT volumes. PLAYGROUND_SCRATCH may point to another directory.
set -euo pipefail

[ "$(uname -s)" = "Darwin" ] || { echo "build-app.sh needs macOS" >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build}"
name="CirclePost Playground"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
scratch="${PLAYGROUND_SCRATCH:-${TMPDIR:-/tmp}/playground-app-build}"

build=(swift build -c release --package-path "$root" --scratch-path "$scratch" --product CirclePostPlayground)
"${build[@]}"
bin="$("${build[@]}" --show-bin-path)/CirclePostPlayground"

commit="$(git -C "$root" rev-parse --short HEAD 2>/dev/null || echo unknown)"
app="$work/$name.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin" "$app/Contents/MacOS/CirclePostPlayground"
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>CFBundleExecutable</key><string>CirclePostPlayground</string>
  <key>CFBundleIdentifier</key><string>org.circlepost.playground</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>$commit</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"

mkdir -p "$out"
rm -rf "${out:?}/$name.app"
ditto "$app" "$out/$name.app"
echo "built: $out/$name.app ($commit, ad-hoc signed)"
