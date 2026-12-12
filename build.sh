#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="TX Helper.app/Contents"
pkg="${NULLMOTH_ROOT:-}"
mkdir -p Build "$app/MacOS" "$app/Resources/licenses"
if [[ ! -f Resources/Logo.icns ]]; then
  mkdir -p Build/Logo.iconset
  sed -n '1,/^extension View {/p' Sources/Panel.swift | sed '$d' > Build/Mark.swift
  xcrun swiftc -module-cache-path Build/cache -swift-version 5 -parse-as-library Build/Mark.swift Tools/Logo.swift Sources/Hardware.swift -o Build/logo
  Build/logo
  iconutil -c icns -o Resources/Logo.icns Build/Logo.iconset
fi
cp Resources/Info.plist "$app/"
cp Resources/{Logo.icns,使用说明.txt} "$app/Resources/"
nv="$pkg/Library/NullMoth/boost/nvmtl-boost"
if [[ -n "$pkg" && -f "$nv" ]]; then
  [[ "$(shasum -a 256 "$nv" | awk '{print $1}')" == 7dd80566a00f945d4b3224564865956a04e26f254fd806eac8fec42853718c07 ]]
  cp "$pkg"/licenses/*.txt "$pkg"/licenses/*.rst "$app/Resources/licenses/"
  cp "$nv" "$app/MacOS/nvmtl-boost"
  chmod 755 "$app/MacOS/nvmtl-boost"
elif [[ -f "$app/MacOS/nvmtl-boost" ]]; then
  echo "构建目录已有提频组件，需指定 NULLMOTH_ROOT 或使用新的构建目录" >&2
  exit 1
fi
xcrun clang -arch x86_64 -mmacosx-version-min=26 -O2 -Wall -Wextra -Werror Sources/BoostHost.c -o "$app/MacOS/TXBoostHost"
codesign -s - --force "$app/MacOS/TXBoostHost"
xcrun swiftc -target x86_64-apple-macosx26.0 -module-cache-path Build/cache -swift-version 5 -parse-as-library -O -whole-module-optimization Sources/*.swift -o "$app/MacOS/TXHelper"
plutil -lint "$app/Info.plist"
codesign --force -s - "TX Helper.app"
codesign --verify --deep --strict --verbose=2 "TX Helper.app"
