#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="时间待办"
PRODUCT_NAME="TodoCalendarMacApp"
APP_DIR="$ROOT_DIR/Build/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
PLUGINS_DIR="$CONTENTS_DIR/PlugIns"
ICON_FILE="$ROOT_DIR/Resources/AppIcon.icns"

cd "$ROOT_DIR"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

swift build -c release --product "$PRODUCT_NAME"
BIN_DIR="$(swift build -c release --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$PLUGINS_DIR"

cp "$BIN_DIR/$PRODUCT_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
if [[ -f "$ICON_FILE" ]]; then
	cp "$ICON_FILE" "$RESOURCES_DIR/AppIcon.icns"
fi
WIDGET_APPEX="$(find "$HOME/Library/Developer/Xcode/DerivedData" -path '*/Build/Products/Debug/TodoCalendarWidgetsMac.appex' -type d -print 2>/dev/null | sort | tail -1 || true)"
if [[ -n "$WIDGET_APPEX" && -d "$WIDGET_APPEX" ]]; then
	cp -R "$WIDGET_APPEX" "$PLUGINS_DIR/TodoCalendarWidgetsMac.appex"
fi

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh_CN</string>
	<key>CFBundleDisplayName</key>
	<string>$APP_NAME</string>
	<key>CFBundleExecutable</key>
	<string>$APP_NAME</string>
	<key>CFBundleIdentifier</key>
	<string>com.local.TodoCalendarMacApp</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>$APP_NAME</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>0.1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSCalendarsFullAccessUsageDescription</key>
	<string>用于把待办事项同步到系统日历，并保留清晰的时间与地点。</string>
	<key>NSCalendarsUsageDescription</key>
	<string>用于把待办事项同步到系统日历。</string>
	<key>NSRemindersFullAccessUsageDescription</key>
	<string>用于把苹果提醒事项导入到时间待办中统一管理。</string>
	<key>NSRemindersUsageDescription</key>
	<string>用于读取苹果提醒事项并导入到待办列表。</string>
	<key>NSAppleEventsUsageDescription</key>
	<string>用于读取提醒事项 App 中未完成的项目并导入到时间待办。</string>
	<key>NSLocationWhenInUseUsageDescription</key>
	<string>用于搜索和展示待办事项的具体地点。</string>
	<key>NSMicrophoneUsageDescription</key>
	<string>用于语音输入待办事项和语音撤销。</string>
	<key>NSSpeechRecognitionUsageDescription</key>
	<string>用于识别语音中的待办事项内容和撤销指令。</string>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST

if command -v codesign >/dev/null 2>&1; then
	codesign --force --deep --sign - "$APP_DIR" >/dev/null
fi

if command -v SetFile >/dev/null 2>&1; then
	SetFile -a V "$APP_DIR" >/dev/null 2>&1 || true
elif command -v chflags >/dev/null 2>&1; then
	chflags hidden "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "$APP_DIR"
