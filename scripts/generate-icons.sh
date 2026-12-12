#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
/usr/bin/xcrun swift scripts/generate-icons.swift "$PWD"
/usr/bin/iconutil -c icns Resources/Brand/AppIcon.iconset -o Resources/Brand/AppIcon.icns
print "$PWD/Resources/Brand/AppIcon.icns"
