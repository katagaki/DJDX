#!/bin/sh
set -e
cd "$(dirname "$0")/.."
IIDX="DJDX/Games/beatmania IIDX"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
swiftc \
    DJDX/Extensions/String.swift \
    DJDX/Extensions/LinearGradient.swift \
    "DJDX/View Modifiers/FullComboRainbow.swift" \
    "$IIDX/Data Types/IIDXClearType.swift" \
    "$IIDX/Data Types/IIDXDJLevel.swift" \
    "$IIDX/Data Types/IIDXDifficulty.swift" \
    "$IIDX/Data Types/IIDXLevel.swift" \
    "$IIDX/Data Types/IIDXPlayType.swift" \
    "$IIDX/Data Types/IIDXSong.swift" \
    "$IIDX/Data Types/IIDXSongMetadata.swift" \
    "$IIDX/Data Types/IIDXSongRecord.swift" \
    "$IIDX/Sessions/IIDXCapturedPlay.swift" \
    "$IIDX/Sessions/IIDXCapturedPlayState.swift" \
    "$IIDX/Sessions/IIDXResultParser.swift" \
    "${MERGE_SOURCE:-$IIDX/Sessions/IIDXUnifiedScores.swift}" \
    Tests/IIDXUnifiedScoresTests.swift \
    -o "$OUT/tests"
"$OUT/tests"
