#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
swiftc overlay/ios/brave-ios/Sources/Shared/MobileProfiles.swift tests/SessionTests.swift -o "$temp/check"
for phase in initial first second return original; do
  HOME="$temp" XDG_DATA_HOME="$temp" XDG_CONFIG_HOME="$temp/config" "$temp/check" "$temp" "$phase"
done
