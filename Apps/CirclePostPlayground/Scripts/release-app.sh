#!/usr/bin/env bash
# Makes the download of CirclePost Playground on the Mac of the owner. It
# publishes nothing. Docs/Releasing.md has the whole way.
#
#   Scripts/release-app.sh check    0.1.0   # looks at certificate, profile and commit
#   Scripts/release-app.sh build    0.1.0   # app and disk image, signed with Developer ID
#   Scripts/release-app.sh notarize 0.1.0   # sends the image to Apple and waits
#   Scripts/release-app.sh verify   0.1.0   # what a Mac checks on the first start
#
# PLAYGROUND_IDENTITY  fingerprint, if there is more than one certificate
# PLAYGROUND_PROFILE   notarytool profile in the keychain, default circlepost
# PLAYGROUND_OUT       default ~/CirclePost-Playground-VERSION, on APFS
set -euo pipefail

usage() { sed -n '5,8s/^# *//p' "$0" >&2; exit 2; }
[ $# -eq 2 ] || usage
step="$1" version="$2"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
[ "$(uname -s)" = "Darwin" ] || { echo "release-app.sh needs macOS" >&2; exit 1; }
root="$(cd "$(dirname "$0")/.." && pwd)"
name="CirclePost Playground"
profile="${PLAYGROUND_PROFILE:-circlepost}"
out="${PLAYGROUND_OUT:-$HOME/CirclePost-Playground-$version}"
app="$out/$name.app"
file="CirclePost-Playground-$version.dmg"
image="$out/$file"

identity() {
  local found
  found="${PLAYGROUND_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}' | sort -u)}"
  [ -n "$found" ] || { echo "No certificate \"Developer ID Application\" in the keychain." >&2; return 1; }
  [ "$(wc -l <<<"$found")" -eq 1 ] || { echo "More than one certificate. Set PLAYGROUND_IDENTITY." >&2; return 1; }
  echo "$found"
}

# The download has to match a public commit.
public_commit() {
  [ -z "$(git -C "$root" status --porcelain)" ] || { echo "There are local changes." >&2; return 1; }
  git -C "$root" fetch -q origin main
  git -C "$root" merge-base --is-ancestor HEAD origin/main || { echo "This commit is not on main." >&2; return 1; }
  git -C "$root" rev-parse HEAD
}

case "$step" in
check)
  echo "certificate: $(identity)"
  xcrun notarytool history --keychain-profile "$profile" >/dev/null
  echo "profile: $profile"
  echo "commit: $(public_commit)"
  ;;
build)
  sign="$(identity)"
  commit="$(public_commit)"
  [ ! -e "$out" ] || { echo "$out exists already. Look at it and move it away." >&2; exit 1; }
  PLAYGROUND_VERSION="$version" PLAYGROUND_ARCHS="arm64 x86_64" PLAYGROUND_IDENTITY="$sign" "$root/Scripts/build-app.sh" "$out"
  codesign -d --verbose=2 "$app" 2>&1 | grep -E "^(Authority=Developer ID Application|TeamIdentifier|Timestamp|CodeDirectory.*runtime)"
  content="$(mktemp -d)"
  trap 'rm -rf "$content"' EXIT
  ditto "$app" "$content/$name.app"
  ln -s /Applications "$content/Applications"
  hdiutil create -quiet -fs HFS+ -format UDZO -volname "$name" -srcfolder "$content" "$image"
  codesign --sign "$sign" --timestamp "$image"
  echo "$commit" > "$out/commit.txt"
  echo "built: $image. Not notarized yet."
  ;;
notarize)
  xcrun notarytool submit "$image" --keychain-profile "$profile" --wait --output-format json | tee "$out/notarization.json"
  [ "$(plutil -extract status raw "$out/notarization.json")" = "Accepted" ] || {
    echo "Not accepted. Read: xcrun notarytool log <id> --keychain-profile $profile" >&2; exit 1; }
  xcrun stapler staple "$image"
  # The checksum counts after stapling, which changes the file.
  (cd "$out" && shasum -a 256 "$file" > "$file.sha256" && cat "$file.sha256")
  ;;
verify)
  (cd "$out" && shasum -a 256 -c "$file.sha256")
  xcrun stapler validate "$image"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
  volume="$(mktemp -d)"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$volume" "$image"
  trap 'hdiutil detach -quiet "$volume"' EXIT
  codesign --verify --strict --deep "$volume/$name.app"
  spctl --assess --type execute --verbose=2 "$volume/$name.app"
  program="$volume/$name.app/Contents/MacOS/CirclePostPlayground"
  lipo "$program" -verify_arch arm64 x86_64
  # Only libraries of the system: nothing of this Mac may be needed elsewhere.
  if otool -arch all -L "$program" | grep '^\s' | grep -vE '^\s+(/usr/lib/|/System/Library/)'; then
    echo "The app needs the libraries above." >&2; exit 1
  fi
  echo "ready: $image, commit $(cat "$out/commit.txt")"
  ;;
*) usage ;;
esac
