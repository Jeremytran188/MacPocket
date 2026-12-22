#!/bin/bash
set -euo pipefail

bundle="${1:?Expected the path to MacPocket.app}"
output="${2:?Expected the output DMG path}"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

ditto "$bundle" "$stage/MacPocket.app"
codesign --verify --strict "$stage/MacPocket.app"
ln -s /Applications "$stage/Applications"
hdiutil create -volname MacPocket -srcfolder "$stage" -format UDZO "$output"
hdiutil verify "$output"
