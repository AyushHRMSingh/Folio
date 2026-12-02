#!/bin/zsh
# Fetches the pinned Eclipse Temurin 21 JRE (Apple Silicon) into Resources/jre, which install.sh bundles into Folio.app.
# Run once; the archive is cached in .jre-cache and checked against the pinned SHA-256 every time.
set -euo pipefail
cd "${0:A:h}/.."

VERSION="jdk-21.0.13.1+2"
FILE="OpenJDK21U-jre_aarch64_mac_hotspot_21.0.13.1_2.tar.gz"
URL="https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13.1%2B2/$FILE"
SHA256="848feb1906c7de79de4f8391636042193fbd46eff86e26299506c4656f62c260"

mkdir -p .jre-cache
ARCHIVE=".jre-cache/$FILE"
[ -f "$ARCHIVE" ] || curl -fL --retry 3 -o "$ARCHIVE" "$URL"
GOT="$(shasum -a 256 "$ARCHIVE" | awk '{print $1}')"
if [ "$GOT" != "$SHA256" ]; then
  echo "Checksum mismatch for $FILE (got $GOT). Deleting it; nothing was installed." >&2
  rm -f "$ARCHIVE"; exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
tar -xzf "$ARCHIVE" -C "$TMP"
HOME_DIR="$(echo "$TMP"/*/Contents/Home)"
[ -x "$HOME_DIR/bin/java" ] || { echo "Unexpected archive layout." >&2; exit 1; }
rm -rf Resources/jre
cp -R "$HOME_DIR" Resources/jre
echo "Bundled JRE ready: Resources/jre ($VERSION, $(du -sh Resources/jre | awk '{print $1}'))"
