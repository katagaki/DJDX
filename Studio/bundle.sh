#!/bin/bash
# Build DJDXStudio (release) and assemble "DJDX PEAK Studio.app".
set -euo pipefail

cd "$(dirname "$0")"   # repo root (this script lives at the root)

APP_NAME="DJDX PEAK Studio"
BUILD_DIR=".build/release"
# Build intermediates live in .build; the finished .app ships to Outputs/.
DIST_DIR="Outputs"
APP="${DIST_DIR}/${APP_NAME}.app"

echo "› swift build -c release"
swift build -c release

echo "› assembling ${APP}"
mkdir -p "${DIST_DIR}"
rm -rf "${APP}"
mkdir -p "${APP}/Contents/MacOS" "${APP}/Contents/Resources"

cp "${BUILD_DIR}/DJDXStudio" "${APP}/Contents/MacOS/DJDXStudio"
cp "Resources/Info.plist" "${APP}/Contents/Info.plist"

echo "› ad-hoc codesign"
codesign --force --sign - "${APP}" >/dev/null 2>&1 || echo "  (codesign skipped)"

echo "✓ built ${APP}"
echo "  open \"${APP}\""
