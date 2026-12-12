#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Build
xcrun clang++ -std=c++17 -Wall -Wextra -Werror -fsanitize=address,undefined Tests/Driver.cpp -o Build/policy
Build/policy
xcrun swiftc -module-cache-path Build/cache -swift-version 5 -parse-as-library Sources/{State,Boost,Hardware}.swift Tests/Logic.swift -o Build/logic
Build/logic
xcrun swiftc -module-cache-path Build/cache -swift-version 5 -parse-as-library Sources/Hardware.swift Tests/Probe.swift -o Build/probe
Build/probe
