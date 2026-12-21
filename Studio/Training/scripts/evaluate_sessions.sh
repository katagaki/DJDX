#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="../../Apple/DJDX"
sessions="$app/Games/beatmania IIDX/Sessions"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for name in IIDXResultDetector IIDXDigitsDetector IIDXPlayStyleClassifier IIDXRankClassifier; do
    xcrun coremlcompiler compile "$sessions/Models/$name.mlpackage" "$work" >/dev/null
done
swiftc -O scripts/evaluate_sessions.swift \
    "$sessions"/{DetectedRegion,IIDXResultDetection,IIDXDigitRecognizer,IIDXPlayStyleRecognizer,IIDXEXScore}.swift \
    "$sessions"/{IIDXJudgementReader,IIDXRankRecognizer,IIDXResultReader,IIDXResultParser,IIDXSessionTextRecognizer}.swift \
    "$sessions"/../"Data Types"/IIDX{Level,DJLevel,PlayType,ClearType}.swift \
    "$app"/Extensions/{String,LinearGradient}.swift "$app/View Modifiers/FullComboRainbow.swift" -o "$work/evaluate"
"$work/evaluate" "${1:-../Inputs/Sessions/all.tsv}"
