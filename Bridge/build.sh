#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=Build/TX6Bridge.kext/Contents
mkdir -p "$out/MacOS"
sdk="${MAC_KERNEL_SDK:-deps/MacKernelSDK}"
flags=(-arch x86_64 -mmacosx-version-min=10.15 -mkernel -fno-common -fno-stack-check -fno-builtin -mno-red-zone -fvisibility=hidden -O2 -Wall -Werror -DKERNEL -D__ACIDANTHERA_MAC_SDK=2600 -nostdinc -isystem "$sdk/Headers" -isystem "$(xcrun clang -print-resource-dir)/include")
xcrun clang++ "${flags[@]}" -fapple-kext -std=gnu++17 -fno-exceptions -fno-rtti -fno-threadsafe-statics -c Bridge/Bridge.cpp -o Build/kernel.o
xcrun clang "${flags[@]}" -fvisibility=default -c Bridge/module.c -o Build/module.o
xcrun ld -arch x86_64 -kext -platform_version macos 10.15 26.0 -no_adhoc_codesign -L "$sdk/Library/x86_64" Build/kernel.o Build/module.o -lkmod -o "$out/MacOS/TX6Bridge"
cp Bridge/Info.plist "$out/"
plutil -lint "$out/Info.plist"
