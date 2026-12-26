#!/usr/bin/env bash
# Builds CirclePost Playground as a double-clickable app.
#
#   Scripts/build-app.sh [output directory]   # default: build/
#
# Without more it builds for the processor of this Mac and signs ad hoc: for
# this Mac only, not for passing on. release-app.sh uses the same script with
#   PLAYGROUND_VERSION   version of the app, default 0.0.0
#   PLAYGROUND_ARCHS     "arm64 x86_64" for every Mac
#   PLAYGROUND_IDENTITY  fingerprint of a Developer ID certificate
#
# Build and signature happen on the system volume, because codesign refuses
# bundles on exFAT volumes. PLAYGROUND_SCRATCH may point to another directory.
set -euo pipefail

[ "$(uname -s)" = "Darwin" ] || { echo "build-app.sh needs macOS" >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build}"
name="CirclePost Playground"
version="${PLAYGROUND_VERSION:-0.0.0}"
identity="${PLAYGROUND_IDENTITY:--}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
scratch="${PLAYGROUND_SCRATCH:-${TMPDIR:-/tmp}/playground-app-build}"

app="$work/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
programs=()
for arch in ${PLAYGROUND_ARCHS:-$(uname -m)}; do
  build=(swift build -c release --force-resolved-versions --package-path "$root" --scratch-path "$scratch" --arch "$arch" --product CirclePostPlayground)
  "${build[@]}"
  programs+=("$("${build[@]}" --show-bin-path)/CirclePostPlayground")
done
lipo -create "${programs[@]}" -output "$app/Contents/MacOS/CirclePostPlayground"
strip -x "$app/Contents/MacOS/CirclePostPlayground"
cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/"
"$root/Scripts/notices.py" "$scratch/checkouts" "$app/Contents/Resources/THIRD-PARTY-NOTICES.txt"

commit="$(git -C "$root" rev-parse --short=12 HEAD)"
# macOS compares builds by a number.
number="$(git -C "$root" rev-list --count HEAD)"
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
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$number</string>
  <key>CirclePostCommit</key><string>$commit</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
if [ "$identity" = "-" ]; then
  codesign --force --sign - --timestamp=none "$app"
else
  # Apple notarizes only programs with the hardened runtime and a timestamp.
  codesign --force --sign "$identity" --options runtime --timestamp "$app"
fi
codesign --verify --strict "$app"

mkdir -p "$out"
rm -rf "${out:?}/$name.app"
ditto "$app" "$out/$name.app"
echo "built: $out/$name.app ($version, $commit, $(lipo -archs "$app/Contents/MacOS/CirclePostPlayground"), signed with $identity)"
