# nsz

Lossless compression for logs, text and conversation context, with sealing to a recipient.
macOS, Apple silicon. Binaries only; see [LICENSE](LICENSE) (proprietary, all rights reserved).

Download from [Releases](../../releases).

## What it does

- `nsz compress` / `nsz decompress`: lossless LZMA2 in a 10–14 byte envelope that records the length
  and a CRC-32 of the original. Data that does not compress is stored, so a file grows by at most the
  envelope. Decompression is bounded (`--max`) and also reads plain `.xz` files.
- `nsz keygen` / `nsz seal` / `nsz open`: compress, **then** encrypt to a recipient. The file key comes
  from a hybrid key exchange (a fresh ML-KEM-768 encapsulation, FIPS 203, combined with a second leg
  by HKDF over the transcript); the body is AES-256-CTR with HMAC-SHA256, and the tag is checked before
  anything is decompressed or written. A sealed file is the compressed size plus 1,169 bytes.
- `nsz test`, `nsz info`, `nsz bench`.

nsz never deletes a file and refuses to overwrite one without `-f`. Outputs are written to a temporary
file and renamed into place.

```
nsz compress app.log                 # app.log.nsz
nsz decompress app.log.nsz           # app.log
nsz keygen -o alice                  # alice.key (mode 0600, keep it) and alice.pub (share it)
nsz seal -r alice.pub report.json    # report.json.nszs
nsz open -k alice.key report.json.nszs
tail -f app.log | nsz compress > app.log.nsz
```

Compression saves storage and transfer. It does not enlarge a language model's context window: a
model reads the restored text.

## Install

- **Installer package** (`nsz-<version>-macos-arm64.pkg`): installs `/usr/local/bin/nsz`.
  `sudo installer -pkg nsz-<version>-macos-arm64.pkg -target /`
- **Binary** (`nsz-<version>-macos-arm64.zip`): unzip and put `nsz` on your `PATH`.

The releases are signed with Developer ID (team `4HMYMNKRGB`) and are **not notarized**. macOS
therefore warns about a downloaded copy. Check the checksum first, then either install the package
from Terminal as above, or clear the download flag on the binary:
`xattr -d com.apple.quarantine nsz`.

## Verifying a download

```
shasum -a 256 -c SHA256SUMS
codesign -dvv nsz 2>&1 | grep -E 'TeamIdentifier|flags'   # TeamIdentifier=4HMYMNKRGB, flags=0x10000(runtime)
pkgutil --check-signature nsz-<version>-macos-arm64.pkg  # Developer ID Installer: qomputeai inc (4HMYMNKRGB)
```

The `nsz` binary is a self-executing container: a signed loader followed by an encoded payload that
the loader verifies before it runs. `codesign --verify --strict` therefore reports the appended
payload; that is expected. A changed byte in the payload stops the loader, and a changed byte in the
loader is stopped by macOS code signing.

## Building

The release is built from a private source tree. `scripts/build-release.sh` and the `Makefile` record
exactly how: the commands, the signing identities, the checks run before anything is published, and
what each release asset contains. They are published for transparency; see section 3 of the licence.
