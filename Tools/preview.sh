#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
xcrun swiftc -module-cache-path Build/cache -swift-version 5 -parse-as-library Sources/{State,Boost,Hardware,Panel}.swift Tests/Preview.swift -o Build/preview
Build/preview
