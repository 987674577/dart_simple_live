#!/usr/bin/env bash
# Local build helper for dart_simple_live (Windows + Android).
# Usage: scripts/build_local.sh [windows|android|tv|all]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/simple_live_app"
TV="$ROOT/simple_live_tv_app"

export FLUTTER="${FLUTTER:-D:/Flutter/flutter-3.47.1/bin/flutter.bat}"
export PUB_CACHE="${PUB_CACHE:-D:/Flutter/pub-cache}"
export JAVA_HOME="${JAVA_HOME:-D:/Android/jbr}"
export ANDROID_HOME="${ANDROID_HOME:-D:/AndroidSDK}"
export NUGET_PACKAGES="${NUGET_PACKAGES:-D:/Nuget/packages}"
# MSYS: keep the Windows form with a semicolon, otherwise CMake cannot see nuget.exe.
export PATH="D:\\tools\\nuget;${PATH:-}"
# Plugin sources contain non-GBK characters and are compiled with /WX.
export CFLAGS="/utf-8"
# MSVC 14.51 hard-errors on <experimental/coroutine>, which flutter_inappwebview uses.
export CXXFLAGS="/utf-8 /D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS"
# git dependency dart_quickjs: rewrite github.com through the mirror for this process only.
export GIT_CONFIG_COUNT="${GIT_CONFIG_COUNT:-1}"
export GIT_CONFIG_KEY_0="${GIT_CONFIG_KEY_0:-url.https://ghproxy.net/https://github.com/.insteadOf}"
export GIT_CONFIG_VALUE_0="${GIT_CONFIG_VALUE_0:-https://github.com/}"

stage_windows_archives() {
  mkdir -p "$APP/build/windows/x64"
  cp -n "D:/tools/mpv/mpv-dev-x86_64-20230924-git-652a1dd.7z" "$APP/build/windows/x64/"
  cp -n "D:/tools/mpv/ANGLE.7z" "$APP/build/windows/x64/"
}

build_windows() {
  stage_windows_archives
  cd "$APP"
  "$FLUTTER" pub get
  # A stale NUGET-NOTFOUND in the CMake cache survives a PATH change.
  rm -f "$APP/build/windows/x64/CMakeCache.txt"
  "$FLUTTER" build windows --release
}

build_android() {
  cd "$APP"
  "$FLUTTER" pub get
  "$FLUTTER" build apk --release
}

build_tv() {
  cd "$TV"
  "$FLUTTER" pub get
  "$FLUTTER" build apk --release
}

case "${1:-all}" in
  windows) build_windows ;;
  android) build_android ;;
  tv) build_tv ;;
  all) build_windows; build_android ;;
  *) echo "usage: $0 [windows|android|tv|all]" >&2; exit 2 ;;
esac
