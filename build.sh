#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dir="$(mktemp -d "${TMPDIR:-/tmp}/CloudPauseBuild.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
cache="${TMPDIR:-/tmp}/CloudPauseModules"
app="$dir/CloudPause.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
xcrun swift -module-cache-path "$cache" BuildTools/Icon.swift "$app/Contents/Resources/CloudPause.icns"
xcrun swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -module-cache-path "$cache" App/*.swift -o "$app/Contents/MacOS/CloudPause"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"
if [ -e CloudPause.app ]; then
    test "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' CloudPause.app/Contents/Info.plist)" = "de.neuzeit.cloudpause"
    mv CloudPause.app "$dir/previous.app"
fi
mv "$app" CloudPause.app
echo "$PWD/CloudPause.app"
