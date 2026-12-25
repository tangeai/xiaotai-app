#!/bin/bash
# Run the simulator-only helper unchanged against macOS CoreVideo.
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -f "$tmp/main.swift" "$tmp/check"; rmdir "$tmp"' EXIT
{
  printf 'import Foundation\nimport CoreVideo\n'
  sed -n '/^private func simulatorTextureBuffer(/,/^}$/p' ios/SimulatorTexture.swift
  cat test/ios/iosurface_cases.swift
} > "$tmp/main.swift"
xcrun swiftc "$tmp/main.swift" -o "$tmp/check"
"$tmp/check"
