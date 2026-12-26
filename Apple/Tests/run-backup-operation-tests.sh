#!/bin/sh
set -e
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -swift-version 6 -parse-as-library \
    DJDX/Classes/BackupOperationCoordinator.swift \
    Tests/BackupOperationCoordinatorTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
