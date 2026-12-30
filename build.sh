#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build_dir="$PWD/build"
app="$build_dir/Leafmark.app/Contents"
flags=(-O)
sources=(Sources/*.swift)
if [[ "${1:-}" == "--test" ]]; then
    app="$build_dir/Tests.app/Contents"
    flags=(-D SMOKE_TEST)
    sources+=(Tests/Smoke.swift)
fi
mkdir -p "$build_dir/ModuleCache" "$app/MacOS" "$app/Resources/Vendor"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$build_dir/ModuleCache" "${flags[@]}" "${sources[@]}" \
    -o "$app/MacOS/Leafmark"
plutil -lint Info.plist
cp Info.plist "$app/"
if [[ "${1:-}" == "--test" ]]; then
    plutil -replace CFBundleIdentifier -string local.leafmark.tests "$app/Info.plist"
    plutil -remove CFBundleDocumentTypes "$app/Info.plist"
fi
cp Resources/Vendor/{markdown-it,mermaid}.* "$app/Resources/Vendor/"
cp Resources/{Reader.js,Diagrams.js,Reader.css,Welcome.md,lake.svg} "$app/Resources/"
cp Icon/Leafmark.icns "$app/Resources/"
codesign --force --sign - --timestamp=none "${app%/Contents}"
codesign --verify --strict "${app%/Contents}"
if [[ "${1:-}" == "--test" ]]; then
    "$app/MacOS/Leafmark"
else
    echo "Built ${app%/Contents}"
fi
