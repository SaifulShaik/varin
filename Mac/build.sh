#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app=Pinch.app/Contents
# Preserve the installed identity unless the builder explicitly chooses a different one.
previous=$(codesign -dv --verbose=2 Pinch.app 2>&1 | sed -n 's/^Authority=//p' | head -1)
identity=${PINCH_SIGN_IDENTITY:-${previous:--}}
if [[ "$identity" != "-" ]] && ! security find-identity -v -p codesigning | grep -Fq -- "$identity"; then
    echo "Signing identity unavailable. Build with access to the login keychain." >&2
    exit 1
fi
mkdir -p "$app/MacOS" "$app/Resources"
cp Mac/Info.plist "$app/"
export SWIFT_MODULECACHE_PATH="$PWD/.swift-cache"
swiftc -module-cache-path .swift-cache -swift-version 5 -O -parse-as-library Mac/Gesture.swift Mac/Pinch.swift -o "$app/MacOS/Pinch"
swift -module-cache-path .swift-cache Mac/Icon.swift
codesign --force --sign "$identity" Pinch.app
codesign --verify --strict Pinch.app
