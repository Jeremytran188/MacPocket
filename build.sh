#!/bin/bash
set -euo pipefail

echo "Checking macOS build tools for MacPocket..."

if [[ "$(uname -s)" != Darwin ]]; then
    echo "Run this build script on a Mac." >&2
    exit 1
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools with xcode-select --install, then rerun this script." >&2
    exit 1
fi

project_dir="$(cd "$(dirname "$0")" && pwd)"
build_dir="$project_dir/build"
bundle="$build_dir/MacPocket.app"

mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Frameworks"
version=2.11.0
archive="$build_dir/Sparkle-$version.tar.xz"
sparkle="$build_dir/Sparkle-$version"
checksum=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
if [[ ! -f "$archive" ]]; then
    curl -fLsS --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$archive.part"
    mv "$archive.part" "$archive"
fi
if [[ "$(shasum -a 256 < "$archive" | awk '{print $1}')" != "$checksum" ]]; then
    echo "Sparkle checksum mismatch. Remove $archive and retry." >&2
    exit 1
fi
mkdir -p "$sparkle"
tar -xf "$archive" -C "$sparkle" ./Sparkle.framework ./bin ./LICENSE
mkdir -p "$bundle/Contents/Resources"
logo="$project_dir/d19cab43-e0c4-4cdf-87af-ec1f4abfa080.png"
iconset="$build_dir/MacPocket.iconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$logo" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$logo" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$bundle/Contents/Resources/MacPocket.icns"

cp "$sparkle/LICENSE" "$bundle/Contents/Resources/Sparkle-LICENSE.txt"
ditto "$sparkle/Sparkle.framework" "$bundle/Contents/Frameworks/Sparkle.framework"
cp "$project_dir/Info.plist" "$bundle/Contents/Info.plist"
key_file="$project_dir/SparklePublicKey.txt"
if [[ "${1:-}" == --release ]]; then
    if [[ ! -f "$key_file" ]]; then
        "$sparkle/bin/generate_keys"
        public_key="$("$sparkle/bin/generate_keys" -p)"
        printf '%s\n' "$public_key" > "$key_file"
    fi
    if [[ "$("$sparkle/bin/generate_keys" -p)" != "$(cat "$key_file")" ]]; then
        echo "The Keychain signing key does not match SparklePublicKey.txt." >&2
        exit 1
    fi
fi
if [[ -f "$key_file" ]]; then
    public_key="$(tr -d '[:space:]' < "$key_file")"
    [[ "$public_key" =~ ^[A-Za-z0-9+/]{43}=$ ]] || { echo "Invalid Sparkle public key" >&2; exit 1; }
    plutil -insert SUPublicEDKey -string "$public_key" "$bundle/Contents/Info.plist"
fi

echo "Compiling MacPocket..."
sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O -target arm64-apple-macosx13.0 \
    -sdk "$sdk" \
    -F "$bundle/Contents/Frameworks" -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -framework AppKit -framework CoreGraphics -framework Carbon -framework ServiceManagement \
    -framework Vision \
    "$project_dir/Sources/GlobalShortcut.swift" "$project_dir/Sources/ClipboardHistory.swift" \
    "$project_dir/Sources/ScreenRecognition.swift" "$project_dir/Sources/ScreenScanner.swift" \
    "$project_dir/Sources/ScreenshotMonitor.swift" \
    "$project_dir/Sources/DisplayControl.swift" "$project_dir/Sources/main.swift" \
    -o "$bundle/Contents/MacOS/MacPocket"

echo "Signing and verifying the app..."
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

echo "Built $bundle"

if [[ "${1:-}" == --release ]]; then
    app_version="$(plutil -extract CFBundleShortVersionString raw "$project_dir/Info.plist")"
    release="$(mktemp -d "$build_dir/release.XXXXXX")"
    zip="$release/MacPocket-$app_version.zip"
    ditto -c -k --keepParent "$bundle" "$zip"
    "$sparkle/bin/generate_appcast" --download-url-prefix \
        "https://github.com/Jeremytran188/MacPocket/releases/download/v$app_version/" "$release"
    grep -q 'sparkle:edSignature=' "$release/appcast.xml"
    /bin/bash "$project_dir/scripts/package-dmg.sh" "$bundle" "$release/MacPocket.dmg"
    echo "Attach $release/MacPocket.dmg, $zip and $release/appcast.xml to GitHub release v$app_version."
fi
