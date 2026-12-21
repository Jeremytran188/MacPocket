#!/bin/bash
set -euo pipefail

cd -- "$(dirname "$0")"
bash ./build.sh
echo "Opening MacPocket..."
open "$PWD/build/MacPocket.app"
