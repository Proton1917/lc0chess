#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="${APP_NAME:-Lc0Chess}"
BUILD_DIR="${BUILD_DIR:-$ROOT_DIR/build}"
APP_DIR="$BUILD_DIR/${APP_NAME}.app"
EXEC_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"

SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
export MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-13.0}"

rm -rf "$APP_DIR"
mkdir -p "$EXEC_DIR" "$RES_DIR/weights"

SWIFT_SOURCES=()
while IFS= read -r file; do
  SWIFT_SOURCES+=("$file")
done < <(find "$ROOT_DIR/Sources" -name "*.swift" | sort)

swiftc \
  "${SWIFT_SOURCES[@]}" \
  -o "$EXEC_DIR/$APP_NAME" \
  -sdk "$SDK_PATH" \
  -target arm64-apple-macos13 \
  -framework SwiftUI \
  -framework AppKit \
  -framework Combine

cp "$ROOT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"

REPO_ROOT="$(cd "$ROOT_DIR/.." && pwd)"
LC0_BIN="$REPO_ROOT/build/release/lc0"
WEIGHTS="$REPO_ROOT/weights/BT4-332.pb"

if [[ ! -f "$LC0_BIN" ]]; then
  echo "缺少 lc0：$LC0_BIN"
  exit 1
fi

if [[ ! -f "$WEIGHTS" ]]; then
  echo "缺少权重：$WEIGHTS"
  exit 1
fi

cp "$LC0_BIN" "$RES_DIR/lc0"
chmod +x "$RES_DIR/lc0"
cp "$WEIGHTS" "$RES_DIR/weights/BT4-332.pb"

echo "已生成：$APP_DIR"
