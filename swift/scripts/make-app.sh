#!/bin/bash
# SwiftPM 실행 파일을 .app 번들로 조립한다.
# full Xcode 없이(Command Line Tools만) 동작해야 하므로 xcodebuild를 쓰지 않는다.
#
# usage: make-app.sh [version]   (version 생략 시 swift/VERSION에서 읽음)
#
# swift/ 밖(특히 src-tauri/)에 의존하지 않는다 — Tauri가 제거돼도 그대로 동작하고,
# swift/가 저장소 루트로 승격될 때도 경로 수정이 필요 없다.
set -euo pipefail

SWIFT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_FILE="$SWIFT_DIR/VERSION"
ICNS_SRC="$SWIFT_DIR/Resources/AppIcon.icns"

EXECUTABLE="AppleContainerDesktop"
APP_NAME="Apple Container Desktop"
# Tauri 앱과 동일 — 사용자 데이터(Application Support·Keychain) 호환에 직결되므로 바꾸지 말 것
BUNDLE_ID="com.boostbrothers.apple-container-desktop"
MIN_MACOS="15.0"                                        # Package.swift: .macOS(.v15)

VERSION="${1:-$(cat "$VERSION_FILE" 2>/dev/null | tr -d '[:space:]')}"
[ -n "$VERSION" ] || { echo "error: version을 확인할 수 없습니다 ($VERSION_FILE)" >&2; exit 1; }

echo "==> swift build -c release"
swift build --package-path "$SWIFT_DIR" -c release
BIN_DIR="$(swift build --package-path "$SWIFT_DIR" -c release --show-bin-path)"

APP="$SWIFT_DIR/.build/$EXECUTABLE.app"
echo "==> 번들 정리: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 실행 파일 복사 ($BIN_DIR/$EXECUTABLE)"
cp "$BIN_DIR/$EXECUTABLE" "$APP/Contents/MacOS/$EXECUTABLE"

if [ -f "$ICNS_SRC" ]; then
  echo "==> 아이콘 복사: $ICNS_SRC -> Resources/AppIcon.icns"
  cp "$ICNS_SRC" "$APP/Contents/Resources/AppIcon.icns"
  ICON_ENTRY='	<key>CFBundleIconFile</key>
	<string>AppIcon</string>'
else
  echo "!!  아이콘 없음: $ICNS_SRC 가 없어 아이콘 없이 번들을 만듭니다."
  echo "!!  필요하면 iconset을 만들어 'iconutil -c icns' 로 생성한 뒤 다시 실행하세요."
  ICON_ENTRY=""
fi

echo "==> Info.plist 생성 (v$VERSION)"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleIdentifier</key>
	<string>$BUNDLE_ID</string>
	<key>CFBundleName</key>
	<string>$APP_NAME</string>
	<key>CFBundleDisplayName</key>
	<string>$APP_NAME</string>
	<key>CFBundleExecutable</key>
	<string>$EXECUTABLE</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>$VERSION</string>
	<key>CFBundleVersion</key>
	<string>$VERSION</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>LSMinimumSystemVersion</key>
	<string>$MIN_MACOS</string>
	<key>NSHighResolutionCapable</key>
	<true/>
$ICON_ENTRY
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "==> ad-hoc 코드사인"
if codesign --force --deep --sign - "$APP" 2>&1; then
  codesign -dv "$APP" 2>&1 | sed 's/^/    /'
else
  echo "!!  경고: 코드사인 실패 — 번들은 만들어졌지만 실행이 차단될 수 있습니다."
fi

echo "==> 완료: $APP"
