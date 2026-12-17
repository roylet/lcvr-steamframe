#!/usr/bin/env bash
# Builds the loader and publishes GitHub release v$VERSION with: LCVRLoader.dll, install.sh (checksum filled in)
# and lcvr-steamframe-$VERSION.tar.gz (both together). Run from a clean, pushed main.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(sed -n 's/^VERSION=//p' install.sh)
./build.sh
SHA=$(sha256sum dist/LCVRLoader.dll | cut -d' ' -f1)
sed "s/@LOADER_SHA@/$SHA/" install.sh > dist/install.sh; chmod +x dist/install.sh
cp README.md LICENSE dist/
tar -C dist --transform "s,^,lcvr-steamframe-$VERSION/," -czf "dist/lcvr-steamframe-$VERSION.tar.gz" install.sh LCVRLoader.dll README.md LICENSE
gh release create "v$VERSION" --title "v$VERSION" --notes "LCVR on the Steam Frame. See README for install steps." \
  dist/LCVRLoader.dll dist/install.sh "dist/lcvr-steamframe-$VERSION.tar.gz"
