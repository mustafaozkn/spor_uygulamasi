#!/usr/bin/env bash
# Core/ altındaki saf Swift mantığını derleyip testleri çalıştırır (macOS veya Linux).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)/coretests"
swiftc -swift-version 5 SporTakip/Core/*.swift Tests/CoreTests/main.swift -o "$OUT"
"$OUT" SporTakip/Resources/sample_program.json
