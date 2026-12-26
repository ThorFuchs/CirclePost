#!/usr/bin/env bash
# Builds CirclePost Playground as a double-clickable app.
#
#   Scripts/build-app.sh [output directory]              # for this Mac, default: build/
#   Scripts/build-app.sh --download [output directory]   # the ZIP for passing on
#
# Without --download the app is for the processor of this Mac and has an ad-hoc
# signature. --download builds it for Apple silicon and Intel. The owner sets
# two variables for a file that opens on other Macs without a warning:
#
#   PLAYGROUND_IDENTITY    "Developer ID Application: …", as `security find-identity -v` lists it
#   PLAYGROUND_NOTARY      the profile that `xcrun notarytool store-credentials` made
#
# Both stay on that Mac. Build and signature happen on the system volume,
# because codesign refuses bundles on exFAT volumes. PLAYGROUND_SCRATCH may
# point to another directory.
set -euo pipefail

[ "$(uname -s)" = "Darwin" ] || { echo "build-app.sh needs macOS" >&2; exit 1; }
version="0.1.0"
name="CirclePost Playground"
root="$(cd "$(dirname "$0")/.." && pwd)"
architectures=("$(uname -m)")
download=
if [ "${1:-}" = --download ]; then
  download=1
  architectures=(arm64 x86_64)
  shift
fi
out="${1:-$root/build}"
identity="${PLAYGROUND_IDENTITY:-}"
notary="${PLAYGROUND_NOTARY:-}"
[ -z "$notary" ] || [ -n "$identity" ] || { echo "PLAYGROUND_NOTARY needs PLAYGROUND_IDENTITY" >&2; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
scratch="${PLAYGROUND_SCRATCH:-${TMPDIR:-/tmp}/playground-app-build}"

binaries=()
for architecture in "${architectures[@]}"; do
  build=(swift build -c release --package-path "$root" --scratch-path "$scratch" --arch "$architecture" --product CirclePostPlayground)
  "${build[@]}"
  binaries+=("$("${build[@]}" --show-bin-path)/CirclePostPlayground")
done

commit="$(git -C "$root" rev-parse --short HEAD 2>/dev/null || echo unknown)"
app="$work/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
lipo -create -output "$app/Contents/MacOS/CirclePostPlayground" "${binaries[@]}"
cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/"
# The licenses of everything that is linked in, the Rust crates included.
licenses="$app/Contents/Resources/Licenses"
mkdir "$licenses"
for package in "$scratch"/checkouts/*/; do
  package="$(basename "$package")"
  [ ! -d "$scratch/checkouts/$package/Licenses" ] || cp -R "$scratch/checkouts/$package/Licenses" "$licenses/$package"
  for file in "$scratch/checkouts/$package"/{LICENSE,NOTICE}*; do
    [ ! -f "$file" ] || cp "$file" "$licenses/$package-$(basename "$file" .txt).txt"
  done
done
cp "$scratch/checkouts/CirclePost-SDK/rust/circlepost-ffi/THIRD-PARTY-NOTICES.txt" "$licenses/CirclePost-SDK-rust.txt"
cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>CFBundleExecutable</key><string>CirclePostPlayground</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>org.circlepost.playground</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>CirclePostCommit</key><string>$commit</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
if [ -n "$identity" ]; then
  codesign --force --sign "$identity" --options runtime --timestamp "$app"
  signature="signed"
else
  # With the hardened runtime too, so that a try without a certificate finds what it forbids.
  codesign --force --sign - --options runtime --timestamp=none "$app"
  signature="ad-hoc signed, not for passing on"
fi
codesign --verify --strict "$app"
mkdir -p "$out"

if [ -z "$download" ]; then
  rm -rf "${out:?}/$name.app"
  ditto "$app" "$out/$name.app"
  echo "built: $out/$name.app ($commit, $signature)"
  exit
fi

if [ -n "$notary" ]; then
  ditto -c -k --keepParent "$app" "$work/notarize.zip"
  xcrun notarytool submit "$work/notarize.zip" --keychain-profile "$notary" --wait
  # Fails if Apple did not accept the app.
  xcrun stapler staple "$app"
  spctl --assess --type execute --verbose "$app"
  signature="signed and notarized"
fi
zip="CirclePost-Playground-$version.zip"
rm -f "$out/$zip"
ditto -c -k --keepParent "$app" "$out/$zip"
(cd "$out" && shasum -a 256 "$zip" | tee "$zip.sha256")
echo "built: $out/$zip ($commit, $signature)"
