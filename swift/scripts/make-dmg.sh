#!/bin/bash
# .app 번들을 배포용 DMG로 포장한다.
#
# usage: make-dmg.sh [version]   (생략 시 swift/VERSION)
#
# 이름·구조를 Tauri 산출물과 똑같이 맞춘다 — install.sh를 고치지 않아도 되게:
#   - 파일명   Apple.Container.Desktop_<version>_aarch64.dmg  (install.sh:112 의 "aarch64.dmg" 패턴)
#   - 번들명   "Apple Container Desktop.app"                  (install.sh:134 가 이 이름을 복사)
# 서명은 make-app.sh의 ad-hoc 그대로다. 현행 Tauri 릴리스도 Developer ID 서명·notarization이
# 없고 install.sh가 quarantine을 벗기므로(install.sh:141) 배포 동등성은 유지된다.
set -euo pipefail

SWIFT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

VERSION="${1:-$(cat "$SWIFT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]')}"
[ -n "$VERSION" ] || { echo "error: version을 확인할 수 없습니다 ($SWIFT_DIR/VERSION)" >&2; exit 1; }

APP_NAME="Apple Container Desktop"
VOLNAME="Apple Container Desktop"
DMG="$SWIFT_DIR/.build/Apple.Container.Desktop_${VERSION}_aarch64.dmg"

echo "==> .app 번들 준비 (make-app.sh v$VERSION)"
"$SWIFT_DIR/scripts/make-app.sh" "$VERSION"

APP_SRC="$SWIFT_DIR/.build/AppleContainerDesktop.app"
[ -d "$APP_SRC" ] || { echo "error: 번들이 없습니다: $APP_SRC" >&2; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

echo "==> 스테이징: $APP_NAME.app + /Applications 링크"
cp -R "$APP_SRC" "$STAGE/$APP_NAME.app"
ln -s /Applications "$STAGE/Applications"

echo "==> 기존 DMG 정리"
rm -f "$DMG"

echo "==> DMG 생성 (UDZO, volume '$VOLNAME')"
hdiutil create \
  -volname "$VOLNAME" \
  -srcfolder "$STAGE" \
  -format UDZO \
  -ov \
  -quiet \
  "$DMG"

echo "==> 완료: $DMG"
echo "    $(du -h "$DMG" | cut -f1)"
