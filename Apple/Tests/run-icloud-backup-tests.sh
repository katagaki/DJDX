#!/bin/sh
set -e
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -parse-as-library \
    -target "$(uname -m)-apple-ios26.0-macabi" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -Fsystem "$(xcrun --sdk macosx --show-sdk-path)/System/iOSSupport/System/Library/Frameworks" \
    DJDX/Classes/BackupOperationCoordinator.swift \
    DJDX/Classes/BackgroundTaskCompletion.swift \
    DJDX/Classes/PhaseTimer.swift \
    DJDX/Classes/ZipArchive.swift \
    DJDX/Classes/ZipArchive+Writer.swift \
    DJDX/Classes/ICloudBackupManager.swift \
    DJDX/Classes/ICloudBackupManager+Defaults.swift \
    DJDX/Classes/ICloudBackupManager+SessionImages.swift \
    "DJDX/Games/beatmania IIDX/Sessions/IIDXSessionImageStore.swift" \
    Tests/ICloudBackupSafetyTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
