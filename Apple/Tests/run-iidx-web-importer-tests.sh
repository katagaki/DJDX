#!/bin/sh
set -e
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -parse-as-library \
    -target "$(uname -m)-apple-ios26.0-macabi" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -Fsystem "$(xcrun --sdk macosx --show-sdk-path)/System/iOSSupport/System/Library/Frameworks" \
    DJDX/Enums/ImportFailedReason.swift \
    "DJDX/Views/beatmania IIDX/Imports/IIDXWebImportLogic.swift" \
    Tests/IIDXWebImporterTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
