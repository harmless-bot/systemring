#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

build_dir="$PWD/build"
mkdir -p "$build_dir"
stage="$(mktemp -d "$build_dir/.package.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
flags=(-Xswiftc -file-prefix-map -Xswiftc "$PWD=." -Xswiftc -gnone -Xcc "-ffile-prefix-map=$PWD=.")
app_name="SystemRing.app"
bundle="$stage/$app_name/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources" "$stage/SystemRing.iconset"

swift build -c release "${flags[@]}" --product SystemRing
bin_dir="$(swift build -c release --show-bin-path)"
cp "$bin_dir/SystemRing" "$bundle/MacOS/SystemRing"
if [[ "${1:-}" == "--universal" ]]; then
    case "$(uname -m)" in
        arm64) other_arch=x86_64 ;;
        x86_64) other_arch=arm64 ;;
        *) echo "Unsupported build architecture" >&2; exit 1 ;;
    esac
    cross=(--triple "$other_arch-apple-macosx15.0" --scratch-path "$build_dir/swift-$other_arch")
    swift build -c release "${cross[@]}" "${flags[@]}" --product SystemRing
    cross_bin="$(swift build -c release "${cross[@]}" --show-bin-path)"
    xcrun lipo -create "$bundle/MacOS/SystemRing" "$cross_bin/SystemRing" -output "$stage/SystemRing"
    mv "$stage/SystemRing" "$bundle/MacOS/SystemRing"
fi
xcrun strip -S "$bundle/MacOS/SystemRing"
cp Packaging/Info.plist "$bundle/"
cp LICENSE Sources/SystemRing/Artwork/*.jpg "$bundle/Resources/"
cp "$bin_dir/SystemRing_SystemRing.bundle/RingGlass.metallib" "$bundle/Resources/"
swift Packaging/Icon.swift "$stage/SystemRing.iconset"
iconutil -c icns "$stage/SystemRing.iconset" -o "$bundle/Resources/SystemRing.icns"
plutil -lint "$bundle/Info.plist"
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" "$stage/$app_name"
codesign --verify --deep --strict "$stage/$app_name"
if [[ -d "$build_dir/$app_name" ]]; then mv "$build_dir/$app_name" "$stage/previous.app"; fi
if ! mv "$stage/$app_name" "$build_dir/$app_name"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$build_dir/$app_name"; fi
    exit 1
fi
echo "$build_dir/$app_name"
