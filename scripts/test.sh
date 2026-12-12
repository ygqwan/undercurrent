#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
/usr/bin/xcrun swift test --scratch-path "$PWD/build/.swiftpm"
