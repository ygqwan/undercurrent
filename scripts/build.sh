#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
root="$PWD"
app="$root/build/undercurrent.app"
universal=false
if [[ $# -eq 1 && "$1" == "--universal" ]]; then
    universal=true
elif [[ $# -ne 0 ]]; then
    print -u2 '用法：zsh scripts/build.sh [--universal]'
    exit 2
fi
python3 scripts/version.py check
/bin/mkdir -p "$app/Contents/MacOS"
/bin/mkdir -p "$app/Contents/Resources"
if [[ "$universal" == true ]]; then
    binaries=()
    for architecture in arm64 x86_64; do
        scratch="$root/build/.swiftpm-$architecture"
        triple="$architecture-apple-macosx13.0"
        /usr/bin/xcrun swift build -c release --product undercurrent --triple "$triple" --scratch-path "$scratch"
        bin_dir=$(/usr/bin/xcrun swift build -c release --show-bin-path --triple "$triple" --scratch-path "$scratch")
        binaries+=("$bin_dir/undercurrent")
    done
    /usr/bin/xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/undercurrent"
else
    /usr/bin/xcrun swift build -c release --product undercurrent --scratch-path "$root/build/.swiftpm"
    bin_dir=$(/usr/bin/xcrun swift build -c release --show-bin-path --scratch-path "$root/build/.swiftpm")
    /bin/cp "$bin_dir/undercurrent" "$app/Contents/MacOS/undercurrent"
fi
/bin/cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
/bin/cp "$root/Resources/Brand/AppIcon.icns" "$root/Resources/Brand/AppIcon.png" "$root/Resources/Brand/MenuBarIconTemplate.pdf" "$app/Contents/Resources/"
/bin/cp "$root/LICENSE" "$root/NOTICE" "$app/Contents/Resources/"
/usr/bin/plutil -lint "$app/Contents/Info.plist"
identity="${UNDERCURRENT_SIGNING_IDENTITY:--}"
if [[ "$identity" == '-' ]]; then
    /usr/bin/codesign --force --sign - "$app"
else
    /usr/bin/codesign --force --sign "$identity" --timestamp --options runtime "$app"
fi
/usr/bin/codesign --verify --strict "$app"
print "$app"
