#!/usr/bin/env bash
# Publish a built release to GitHub Releases. Run build-release.sh first.
#
#   scripts/publish-release.sh            # draft release v<VERSION> with the assets
#   PUBLISH=1 scripts/publish-release.sh  # publish it (not a draft)
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$HERE/VERSION")"
OUT="$HERE/dist/$VERSION"
NAME="nsz-${VERSION}-macos-arm64"
REPO="${REPO:-Qompute-AI/nsz}"
for f in nsz "$NAME.zip" "$NAME.pkg" SHA256SUMS BUILD-INFO.txt; do [ -f "$OUT/$f" ] || { echo "missing $OUT/$f (run build-release.sh)" >&2; exit 1; }; done
( cd "$OUT" && shasum -a 256 -c SHA256SUMS >/dev/null ) || { echo "assets do not match SHA256SUMS" >&2; exit 1; }
gh release view "v$VERSION" --repo "$REPO" >/dev/null 2>&1 && { echo "v$VERSION already exists on $REPO" >&2; exit 1; }
NOTES="$(mktemp)"; trap 'rm -f "$NOTES"' EXIT
{
  echo "nsz $VERSION for macOS on Apple silicon. Signed with Developer ID (team 4HMYMNKRGB), not notarized."
  echo
  echo "Install: \`sudo installer -pkg $NAME.pkg -target /\`, or unzip $NAME.zip and put \`nsz\` on your PATH."
  echo "Verify: \`shasum -a 256 -c SHA256SUMS\`. See the README for signature checks."
  echo
  echo '```'; cat "$OUT/SHA256SUMS"; echo '```'
  echo; echo '```'; cat "$OUT/BUILD-INFO.txt"; echo '```'
  echo; echo "Licence: proprietary, all rights reserved (LICENSE)."
} > "$NOTES"
DRAFT=--draft; [ "${PUBLISH:-0}" = 1 ] && DRAFT=
gh release create "v$VERSION" --repo "$REPO" --title "nsz $VERSION" --notes-file "$NOTES" $DRAFT \
  "$OUT/$NAME.pkg" "$OUT/$NAME.zip" "$OUT/SHA256SUMS" "$OUT/BUILD-INFO.txt"
