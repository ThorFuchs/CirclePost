#!/usr/bin/env bash
# Does the app bring everything it needs? Scripts/check-app.sh APP ARCH...
# Nothing of the Mac that built it may be needed elsewhere.
set -euo pipefail
app="$1"
shift
program="$app/Contents/MacOS/CirclePostPlayground"
for file in "$program" "$app"/Contents/Frameworks/*; do
  [ -e "$file" ] || continue
  for arch in "$@"; do
    lipo "$file" -verify_arch "$arch" || { echo "$file is not for $arch" >&2; exit 1; }
  done
  while read -r library; do
    case "$library" in
    /usr/lib/* | /System/Library/*) ;;
    @rpath/*) [ -f "$app/Contents/Frameworks/${library#@rpath/}" ] || { echo "missing in the app: $library" >&2; exit 1; } ;;
    *) echo "not part of macOS: $library" >&2; exit 1 ;;
    esac
  done < <(otool -arch all -L "$file" | awk '/^[[:space:]]/ {print $1}')
done
if otool -arch all -l "$program" | awk '$1 == "path" {print $2}' | grep -vE '^(/usr/lib/|@)'; then
  echo "The program looks for libraries in the folders above." >&2
  exit 1
fi
echo "complete: $app"
