#!/bin/sh
set -e
cd "$(dirname "$0")/.."
SDVX="DJDX/Games/SOUND VOLTEX"
IIDX="DJDX/Games/beatmania IIDX"
DDR="DJDX/Games/Dance Dance Revolution"
POLARIS="DJDX/Games/Polaris Chord"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -parse-as-library \
    -target "$(uname -m)-apple-ios26.0-macabi" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -Fsystem "$(xcrun --sdk macosx --show-sdk-path)/System/iOSSupport/System/Library/Frameworks" \
    DJDX/Extensions/String.swift \
    DJDX/Extensions/LinearGradient.swift \
    "DJDX/View Modifiers/FullComboRainbow.swift" \
    DJDX/Classes/CSwiftV.swift \
    DJDX/Classes/ImportValidation.swift \
    "$SDVX/Data Types/SDVXClearType.swift" \
    "$SDVX/Data Types/SDVXDifficulty.swift" \
    "$SDVX/Data Types/SDVXGrade.swift" \
    "$SDVX/Data Types/SDVXSongRecord.swift" \
    "$IIDX/Data Types/IIDXClearType.swift" \
    "$IIDX/Data Types/IIDXDJLevel.swift" \
    "$IIDX/Data Types/IIDXDifficulty.swift" \
    "$IIDX/Data Types/IIDXLevel.swift" \
    "$IIDX/Data Types/IIDXPlayType.swift" \
    "$IIDX/Data Types/IIDXSong.swift" \
    "$IIDX/Data Types/IIDXSongMetadata.swift" \
    "$IIDX/Data Types/IIDXSongRecord.swift" \
    "$IIDX/Data Types/IIDXTowerEntry.swift" \
    "$DDR/Data Types/DDRDifficulty.swift" \
    "$DDR/Data Types/DDRPlayStyle.swift" \
    "$DDR/Data Types/DDRSongMeta.swift" \
    "$DDR/Data Types/DDRSongRecord.swift" \
    "$DDR/Data Types/String+DDR.swift" \
    "$POLARIS/Data Types/PolarisChordClearType.swift" \
    "$POLARIS/Data Types/PolarisChordDifficulty.swift" \
    "$POLARIS/Data Types/PolarisChordGrade.swift" \
    "$POLARIS/Data Types/PolarisChordSongRecord.swift" \
    Tests/ImportValidationTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
