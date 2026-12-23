#!/bin/sh
set -e
cd "$(dirname "$0")/.."
SDVX="DJDX/Games/SOUND VOLTEX"
IIDX="DJDX/Games/beatmania IIDX"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc -target "$(uname -m)-apple-ios26.0-macabi" \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
    -Fsystem "$(xcrun --sdk macosx --show-sdk-path)/System/iOSSupport/System/Library/Frameworks" \
    DJDX/Extensions/String.swift \
    DJDX/Classes/SongTitleMatcher.swift \
    "$SDVX/Data Types/SDVXClearType.swift" \
    "$SDVX/Data Types/SDVXDifficulty.swift" \
    "$SDVX/Data Types/SDVXGrade.swift" \
    "$SDVX/Data Types/SDVXSongRecord.swift" \
    "$SDVX/Sessions/SDVXCapturedPlay.swift" \
    "$SDVX/Sessions/SDVXJudgementSolver.swift" \
    "$SDVX/Sessions/SDVXResultParser.swift" \
    "$SDVX/Sessions/SDVXUnifiedScores.swift" \
    "$IIDX/Sessions/IIDXCapturedPlay.swift" \
    "$IIDX/Sessions/IIDXCapturedPlayState.swift" \
    "$IIDX/Sessions/IIDXResultParser.swift" \
    "$IIDX/Data Types/IIDXClearType.swift" \
    "$IIDX/Data Types/IIDXDJLevel.swift" \
    "$IIDX/Data Types/IIDXDifficulty.swift" \
    "$IIDX/Data Types/IIDXLevel.swift" \
    "$IIDX/Data Types/IIDXPlayType.swift" \
    "$IIDX/Data Types/IIDXSong.swift" \
    "$IIDX/Data Types/IIDXSongMetadata.swift" \
    "$IIDX/Data Types/IIDXSongRecord.swift" \
    DJDX/Extensions/LinearGradient.swift \
    "DJDX/View Modifiers/FullComboRainbow.swift" \
    Tests/SDVXSessionTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
