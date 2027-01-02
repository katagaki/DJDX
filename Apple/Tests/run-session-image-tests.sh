#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
IIDX="DJDX/Games/beatmania IIDX/Sessions"
OUT="$(mktemp -d /tmp/DJDXSessionImageTests.XXXXXX)"
trap 'rm -f "$OUT/tests"; rmdir "$OUT"' EXIT
SDK="$(xcrun --sdk macosx --show-sdk-path)"
swiftc -swift-version 6 -parse-as-library \
    -target "$(uname -m)-apple-ios26.0-macabi" \
    -sdk "$SDK" -Fsystem "$SDK/System/iOSSupport/System/Library/Frameworks" \
    DJDX/Extensions/String.swift \
    DJDX/Extensions/LinearGradient.swift \
    "DJDX/View Modifiers/FullComboRainbow.swift" \
    "$IIDX/../Data Types/IIDXClearType.swift" \
    "$IIDX/../Data Types/IIDXDJLevel.swift" \
    "$IIDX/../Data Types/IIDXLevel.swift" \
    "$IIDX/../Data Types/IIDXPlayType.swift" \
    "$IIDX/DetectedRegion.swift" \
    "$IIDX/IIDXDigitRecognizer.swift" \
    "$IIDX/IIDXEXScore.swift" \
    "$IIDX/IIDXJudgementReader.swift" \
    "$IIDX/IIDXPlayStyleRecognizer.swift" \
    "$IIDX/IIDXRankRecognizer.swift" \
    "$IIDX/IIDXResultDetection.swift" \
    "$IIDX/IIDXResultParser.swift" \
    "$IIDX/IIDXResultReader.swift" \
    "$IIDX/IIDXSessionImageStore.swift" \
    "$IIDX/IIDXSessionTextRecognizer.swift" \
    "$IIDX/SessionImageRecognition.swift" \
    Tests/SessionImageTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
