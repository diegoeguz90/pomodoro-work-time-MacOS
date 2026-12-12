#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/PomodoroGlass.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
DAEMONS_DIR="$CONTENTS_DIR/Library/LaunchDaemons"
if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
  SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
else
  SDK_PATH="$(xcrun --show-sdk-path)"
fi
ARCH="$(uname -m)"
TARGET="${ARCH}-apple-macosx14.0"

echo "==> Limpiando build anterior..."
rm -rf "$BUILD_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$DAEMONS_DIR"

echo "==> Compilando PomodoroGlassHelper ($TARGET)..."
swiftc \
  -target "$TARGET" \
  -sdk "$SDK_PATH" \
  -O \
  "$ROOT_DIR/Shared/BlockerXPCProtocol.swift" \
  "$ROOT_DIR/PomodoroGlassHelper/HostsFileEditor.swift" \
  "$ROOT_DIR/PomodoroGlassHelper/PacketFilterBlocker.swift" \
  "$ROOT_DIR/PomodoroGlassHelper/HelperService.swift" \
  "$ROOT_DIR/PomodoroGlassHelper/main.swift" \
  -o "$DAEMONS_DIR/com.pomodoroglass.helper"

cp "$ROOT_DIR/PomodoroGlassHelper/com.pomodoroglass.helper.plist" "$DAEMONS_DIR/com.pomodoroglass.helper.plist"

echo "==> Compilando PomodoroGlass ($TARGET)..."
swiftc \
  -parse-as-library \
  -target "$TARGET" \
  -sdk "$SDK_PATH" \
  -O \
  -framework SwiftUI \
  -framework AppKit \
  -framework AVFoundation \
  -framework UserNotifications \
  -framework ServiceManagement \
  "$ROOT_DIR/Shared/BlockerXPCProtocol.swift" \
  "$ROOT_DIR/Shared/Models.swift" \
  "$ROOT_DIR/PomodoroGlass/Managers/SoundManager.swift" \
  "$ROOT_DIR/PomodoroGlass/Managers/NotificationManager.swift" \
  "$ROOT_DIR/PomodoroGlass/Managers/BlockerClient.swift" \
  "$ROOT_DIR/PomodoroGlass/Managers/BrowserConfigManager.swift" \
  "$ROOT_DIR/PomodoroGlass/Managers/PomodoroManager.swift" \
  "$ROOT_DIR/PomodoroGlass/Views/GlassStyles.swift" \
  "$ROOT_DIR/PomodoroGlass/Views/TimerView.swift" \
  "$ROOT_DIR/PomodoroGlass/Views/BlockedDomainsView.swift" \
  "$ROOT_DIR/PomodoroGlass/Views/SettingsView.swift" \
  "$ROOT_DIR/PomodoroGlass/Views/PopoverRootView.swift" \
  "$ROOT_DIR/PomodoroGlass/PomodoroGlassApp.swift" \
  -o "$MACOS_DIR/PomodoroGlass"

cp "$ROOT_DIR/PomodoroGlass/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/PomodoroGlass/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

echo "==> Firmando bundle (ad-hoc)..."
codesign --force --sign - "$DAEMONS_DIR/com.pomodoroglass.helper"
codesign --force --deep --sign - "$APP_BUNDLE"

if [[ "${1:-}" == "--install" ]]; then
  echo "==> Instalando en /Applications/PomodoroGlass.app..."
  rm -rf "/Applications/PomodoroGlass.app"
  ditto "$APP_BUNDLE" "/Applications/PomodoroGlass.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/PomodoroGlass.app" || true
  echo "==> Instalado en /Applications/PomodoroGlass.app"
fi

echo "==> Compilación completada: $APP_BUNDLE"
