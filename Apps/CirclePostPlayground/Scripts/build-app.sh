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
  # The next processor may build to the same place.
  cp "$("${build[@]}" --show-bin-path)/CirclePostPlayground" "$work/$arch"
  programs+=("$work/$arch")
done
program="$app/Contents/MacOS/CirclePostPlayground"
lipo -create "${programs[@]}" -output "$program"
strip -x "$program"

# Older systems lack some libraries of Swift. Xcode has them, and the program
# looks for them there. Take them along, and look in the app instead.
# Newer systems keep using their own in /usr/lib/swift.
frameworks="$app/Contents/Frameworks"
folders="$(otool -l "$program" | awk '$1 == "path" && $2 ~ /^\// && $2 !~ /^\/usr\/lib\// {print $2}' | sort -u)"
for library in $(otool -L "$program" | awk '$1 ~ /^@rpath\// {sub("@rpath/", "", $1); print $1}' | sort -u); do
  found=""
  while read -r folder; do
    if [ -f "$folder/$library" ]; then found="$folder/$library"; fi
  done <<<"$folders"
  [ -n "$found" ] || { echo "$library is in none of: $folders" >&2; exit 1; }
  mkdir -p "$frameworks"
  cp "$found" "$frameworks/"
done
while read -r folder; do
  if [ -n "$folder" ]; then install_name_tool -delete_rpath "$folder" "$program"; fi
done <<<"$folders"
if [ -d "$frameworks" ]; then install_name_tool -add_rpath @executable_path/../Frameworks "$program"; fi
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
sign=(codesign --force --sign "$identity")
if [ "$identity" = "-" ]; then
  sign+=(--timestamp=none)
else
  # Apple notarizes only programs with the hardened runtime and a timestamp.
  sign+=(--options runtime --timestamp)
fi
# From the inside out: the libraries first.
if [ -d "$frameworks" ]; then "${sign[@]}" "$frameworks"/*; fi
"${sign[@]}" "$app"
codesign --verify --strict --deep "$app"

mkdir -p "$out"
rm -rf "${out:?}/$name.app"
ditto "$app" "$out/$name.app"
echo "built: $out/$name.app ($version, $commit, $(lipo -archs "$program"), signed with $identity)"
