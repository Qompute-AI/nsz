#!/usr/bin/env bash
# Build, sign and check an nsz release. Publishes nothing (see publish-release.sh).
#
#   QORE_NS=/path/to/qore/lib/ns scripts/build-release.sh
#
# Needs: the private qore source tree (QORE_NS), its pinned OpenSSL 3.5 (lib/ns/vendor), the
# "Developer ID Application" and "Developer ID Installer" identities for team 4HMYMNKRGB in the
# keychain. Output: dist/<version>/ with
#   nsz                                the self-executing container, renamed from nsz.qsd
#   nsz-<version>-macos-arm64.zip      that binary, zipped
#   nsz-<version>-macos-arm64.pkg      installs /usr/local/bin/nsz (signed with Developer ID Installer)
#   SHA256SUMS, BUILD-INFO.txt
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$HERE/VERSION")"
: "${QORE_NS:?set QORE_NS to the qore lib/ns directory}"
TEAM=4HMYMNKRGB
SIGN_ID="${SIGN_ID:-Developer ID Application: qomputeai inc (${TEAM})}"
INSTALLER_SIGN_ID="${INSTALLER_SIGN_ID:-Developer ID Installer: qomputeai inc (${TEAM})}"
OUT="$HERE/dist/$VERSION"
NAME="nsz-${VERSION}-macos-arm64"
step() { echo "== $*"; }

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "VERSION must be x.y.z, got '$VERSION'" >&2; exit 1; }
[ ! -e "$OUT" ] || { echo "$OUT exists; a version is built once. Bump VERSION or remove it." >&2; exit 1; }
security find-identity -v -p codesigning | grep -qF "$SIGN_ID" || { echo "missing identity: $SIGN_ID" >&2; exit 1; }
security find-identity -v | grep -qF "$INSTALLER_SIGN_ID" || { echo "missing identity: $INSTALLER_SIGN_ID" >&2; exit 1; }
grep -q 'OPENSSL_VERSION_TEXT "OpenSSL 3\.5' "$QORE_NS/vendor/openssl/include/openssl/opensslv.h" \
  || { echo "QORE_NS/vendor/openssl is not OpenSSL 3.5 (run vendor/build-openssl.sh)" >&2; exit 1; }

step "build the container (stub signed with hardened runtime, then encoded; never re-signed)"
make -C "$QORE_NS" --no-print-directory -s nsz.qsd SIGN_ID="$SIGN_ID"
step "probe: 70 checks against the container build (compression, seal/open, damage, limits, files)"
make -C "$QORE_NS" --no-print-directory -s probe-nsz-qsd | tail -1 | grep -q '^PASS: nsz' || { echo "probe failed" >&2; exit 1; }

mkdir -p "$OUT/pkgroot/usr/local/bin"
cp "$QORE_NS/nsz.qsd" "$OUT/nsz"                       # renamed: the release binary has no extension
chmod 755 "$OUT/nsz"
cp "$OUT/nsz" "$OUT/pkgroot/usr/local/bin/nsz"

step "check the binary"
CD="$(codesign -dvv "$OUT/nsz" 2>&1)"
grep -q "^TeamIdentifier=${TEAM}$" <<<"$CD" || { echo "nsz is not signed by team $TEAM" >&2; exit 1; }
grep -q 'flags=0x10000(runtime)' <<<"$CD" || { echo "nsz lacks the hardened runtime" >&2; exit 1; }
[ "$(strings -a "$OUT/nsz" | grep -c -E '/Users/|/home/')" = 0 ] || { echo "nsz embeds a local path" >&2; exit 1; }
"$OUT/nsz" --version | grep -q '^nsz ' || { echo "nsz does not run" >&2; exit 1; }
T="$(mktemp -d)"; trap 'rm -rf "$T" "$OUT/pkgroot"' EXIT
( cd "$T" && head -c 200000 /dev/urandom > r && awk 'BEGIN { for (i = 0; i < 12000; i++) print "INFO poll complete anomalies=0 seq=" i }' > l \
  && "$OUT/nsz" keygen -o k 2>/dev/null && "$OUT/nsz" seal -r k.pub l 2>/dev/null && "$OUT/nsz" open -k k.key -o l2 l.nszs 2>/dev/null \
  && cmp -s l l2 && "$OUT/nsz" compress r 2>/dev/null && "$OUT/nsz" decompress -o r2 r.nsz 2>/dev/null && cmp -s r r2 ) \
  || { echo "round trip failed" >&2; exit 1; }
[ -z "$("$OUT/nsz" --version 2>&1 >/dev/null)" ] || { echo "the loader writes to stderr" >&2; exit 1; }

step "zip and installer package"
( cd "$OUT" && /usr/bin/ditto -c -k --norsrc --noextattr nsz "$NAME.zip" )
pkgbuild --root "$OUT/pkgroot" --identifier ai.qompute.nsz.pkg --version "$VERSION" --install-location / \
  --ownership recommended "$OUT/component.pkg" >/dev/null
productbuild --package "$OUT/component.pkg" --sign "$INSTALLER_SIGN_ID" --timestamp "$OUT/$NAME.pkg" >/dev/null
rm -f "$OUT/component.pkg"
pkgutil --check-signature "$OUT/$NAME.pkg" | grep -q "Developer ID Installer: qomputeai inc (${TEAM})" \
  || { echo "package is not signed by the Installer identity" >&2; exit 1; }
[ "$(pkgutil --payload-files "$OUT/$NAME.pkg" | grep -c '^./usr/local/bin/nsz$')" = 1 ] || { echo "package payload is wrong" >&2; exit 1; }

step "checksums and build record"
( cd "$OUT" && shasum -a 256 nsz "$NAME.zip" "$NAME.pkg" > SHA256SUMS )
{
  echo "nsz $VERSION"
  echo "built        $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  # Builds rewrite tracked .d dependency files and re-render icons; only source changes count here.
  DIRTY="$(git -C "$QORE_NS" diff --name-only HEAD -- . ':(exclude)*.d' ':(exclude)*.png' ':(exclude)*.icns' | wc -l | tr -d ' ')"
  echo "source       qore $(git -C "$QORE_NS" rev-parse --short HEAD)$([ "$DIRTY" = 0 ] && echo ' (sources committed)' || echo " ($DIRTY uncommitted source file(s))")"
  echo "binary       $("$OUT/nsz" --version)"
  echo "openssl      $(sed -n 's/.*OPENSSL_VERSION_TEXT *"\(.*\)".*/\1/p' "$QORE_NS/vendor/openssl/include/openssl/opensslv.h")"
  echo "signing      $SIGN_ID, hardened runtime; package: $INSTALLER_SIGN_ID"
  echo "notarized    no"
} > "$OUT/BUILD-INFO.txt"
cat "$OUT/SHA256SUMS"
echo "== built $OUT"
