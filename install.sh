#!/bin/bash
# tidy를 빌드해 ~/.local/bin에 설치하고, 로그인 시 자동 실행되도록 LaunchAgent를 등록한다.
# 제거: ./install.sh uninstall
set -euo pipefail

LABEL="local.tidy"
BIN_DIR="$HOME/.local/bin"
BIN="$BIN_DIR/tidy"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG_DIR="$HOME/.local/state/tidy"
DOMAIN="gui/$(id -u)"
APP="$HOME/Applications/Tidy.app"
OLD_APP="$HOME/Applications/Tidy 설정.app" # 예전 이름

if [[ "${1:-}" == "uninstall" ]]; then
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  rm -f "$PLIST" "$BIN"
  rm -rf "$APP" "$OLD_APP"
  echo "제거했습니다. 설정(~/.config/tidy)과 기록($LOG_DIR)은 남겨 두었습니다."
  exit 0
fi

cd "$(dirname "$0")"
swift build -c release
mkdir -p "$BIN_DIR" "$LOG_DIR" "$(dirname "$PLIST")"
install -m 755 .build/release/tidy "$BIN"

# 설정 앱: Spotlight/Finder에서 열 수 있도록 .app 번들로 만든다.
rm -rf "$APP" "$OLD_APP"
mkdir -p "$APP/Contents/MacOS"
install -m 755 .build/release/TidySettings "$APP/Contents/MacOS/TidySettings"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>local.tidy.settings</string>
  <key>CFBundleName</key><string>Tidy</string>
  <key>CFBundleExecutable</key><string>TidySettings</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - "$APP" >/dev/null 2>&1

if [[ ! -f "$HOME/.config/tidy/rules.json" ]]; then
  "$BIN" init
fi
"$BIN" check >/dev/null

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$BIN</string><string>watch</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$LOG_DIR/tidy.out.log</string>
  <key>StandardErrorPath</key><string>$LOG_DIR/tidy.err.log</string>
</dict>
</plist>
EOF

launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
launchctl bootstrap "$DOMAIN" "$PLIST"
echo "설치 완료. 설정 앱: $APP"
echo "로그: $LOG_DIR/tidy.out.log"
