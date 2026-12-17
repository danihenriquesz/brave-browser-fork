#!/bin/bash
set -euo pipefail
core="${1:?Pass the prepared Brave Core directory}"
here="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
source = (core / "ios/brave-ios/App/iOS/Delegates/SceneDelegate.swift").read_text()
start = source.index("@MainActor\nprivate final class LiveProfileBackend:")
end = source.index("\nextension UIWindowScene {", start)
snippet = source[start:end].replace(
    "private final class LiveProfileBackend:", "final class LiveProfileBackend:", 1
)
(scratch / "LiveProfileBackend.swift").write_text("import Foundation\n" + snippet + "\n")
PY
swiftc -parse-as-library \
  "$here/LiveProfileBackendSupport.swift" \
  "$here/../overlay/ios/brave-ios/Sources/Shared/ProfileSwitchCoordinator.swift" \
  "$scratch/LiveProfileBackend.swift" "$here/LiveProfileBackendTests.swift" \
  -o "$scratch/live-profile-backend"
"$scratch/live-profile-backend"
