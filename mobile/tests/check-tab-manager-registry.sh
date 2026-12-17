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
source = (core / "ios/brave-ios/Sources/Brave/Frontend/Browser/TabManager.swift").read_text()
if source.count("Self.liveManagers.insert(self)") != 1:
    raise SystemExit("Tab managers are not registered when constructed")
start = source.index("  private static let liveManagers")
end = source.index("  fileprivate var delegates", start)
(scratch / "TabManagerFixture.swift").write_text(
    "import Foundation\nfinal class ProfileWebKitState {}\nfinal class TabManager {\n"
    + source[start:end]
    + "  let webKitState: ProfileWebKitState\n"
    + "  var privateTabCount: Int\n"
    + "  init(_ state: ProfileWebKitState, privateTabs: Int) {\n"
    + "    webKitState = state; privateTabCount = privateTabs\n"
    + "    Self.liveManagers.insert(self)\n  }\n"
    + "  func tabsCountForMode(isPrivate: Bool) -> Int { privateTabCount }\n"
    + "  static func hasTabs(_ state: ProfileWebKitState, excluding: TabManager?) -> Bool {\n"
    + "    hasPrivateTabs(in: state, excluding: excluding)\n  }\n}\n"
)
PY
swiftc -parse-as-library \
  "$core/ios/brave-ios/Sources/Shared/WeakList.swift" \
  "$scratch/TabManagerFixture.swift" "$here/TabManagerRegistryTests.swift" \
  -o "$scratch/tab-manager-registry"
"$scratch/tab-manager-registry"
