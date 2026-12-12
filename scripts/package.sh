#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
if [[ $# -eq 0 ]]; then
    /bin/zsh scripts/build.sh --universal
elif [[ $# -ne 1 || "$1" != '--skip-build' ]]; then
    print -u2 '用法：zsh scripts/package.sh [--skip-build]'
    exit 2
fi
python3 scripts/version.py check
release_version=$(python3 scripts/version.py show --field version)
app="$PWD/build/undercurrent.app"
binary="$app/Contents/MacOS/undercurrent"
architectures=$(/usr/bin/xcrun lipo -archs "$binary")
for architecture in arm64 x86_64; do
    if [[ " $architectures " != *" $architecture "* ]]; then
        print -u2 "发布应用缺少架构：$architecture"
        exit 1
    fi
done
/usr/bin/codesign --verify --strict "$app"
output="$PWD/build/releases/$release_version"
/bin/mkdir -p "$output"
stage=$(/usr/bin/mktemp -d -t undercurrent-package)
trap '/bin/rm -rf "$stage"' EXIT
/usr/bin/ditto "$app" "$stage/undercurrent.app"
/bin/cp LICENSE NOTICE "$stage/"
/bin/cp docs/install-release.md "$stage/安装说明.txt"
/bin/ln -s /Applications "$stage/Applications"
artifacts=()
for variant in universal apple-silicon intel; do
    staged_app="$stage/undercurrent.app"
    if [[ "$variant" != universal ]]; then
        architecture=arm64
        if [[ "$variant" == intel ]]; then architecture=x86_64; fi
        # Each slice already carries its own signature from the universal build.
        /usr/bin/xcrun lipo "$binary" -thin "$architecture" -output "$staged_app/Contents/MacOS/undercurrent"
    fi
    /usr/bin/codesign --verify --strict --all-architectures "$staged_app"
    filename="undercurrent-$release_version-macos-$variant.dmg"
    /usr/bin/hdiutil create -volname "undercurrent $release_version" -srcfolder "$stage" -ov -format UDZO "$output/$filename"
    artifacts+=("$filename")
done
source_archive="undercurrent-$release_version-source.tar.gz"
python3 scripts/package-source.py "$output/$source_archive"
(
    cd "$output"
    /usr/bin/shasum -a 256 "${artifacts[@]}" "$source_archive" > SHA256SUMS
)
print "发布产物：$output"
