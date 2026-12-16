#!/bin/bash
set -euo pipefail
core="${1:?Pass the prepared Brave Core directory}"
here="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

cat > "$scratch/SharedSupport.swift" <<'SWIFT'
public enum AppInfo {
  public static let sharedContainerIdentifier = "brave.profile.preferences.tests"
}
public enum AppConstants {
  public static let isRunningTest = false
}
public final class WeakList<T> {
  private var values: [T] = []
  public init() {}
  public func insert(_ value: T) { values.append(value) }
  public func forEach(_ body: (T) -> Void) { values.forEach(body) }
}
SWIFT
cat > "$scratch/LoggingSupport.swift" <<'SWIFT'
import os.log
extension Logger {
  static var module: Logger { Logger(subsystem: "brave.profile.tests", category: "tests") }
}
SWIFT
cat > "$scratch/ImageSupport.swift" <<'SWIFT'
import Foundation
public final class UIImage {
  public init?(data: Data) { return nil }
  public func jpegData(compressionQuality: Double) -> Data? { nil }
}
SWIFT

swiftc -emit-module -emit-library -module-name Shared \
  "$here/../overlay/ios/brave-ios/Sources/Shared/MobileProfiles.swift" \
  "$scratch/SharedSupport.swift" -emit-module-path "$scratch/Shared.swiftmodule" \
  -o "$scratch/libShared.dylib"

swiftc -parse-as-library -I "$scratch" -L "$scratch" -lShared \
  "$core/ios/brave-ios/Sources/Preferences/Preferences.swift" \
  "$scratch/LoggingSupport.swift" "$here/ProfilePreferencesTests.swift" \
  -o "$scratch/profile-preferences"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-preferences"

# Use the actual data and session code with Brave's Core Data model. UIKit and
# iOS-only file protection are adapted for this macOS regression test.
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import re
import sys

core, scratch = map(Path, sys.argv[1:])
models = core / "ios/brave-ios/Sources/Data/models"
source = (models / "DataController.swift").read_text()
source = source.replace("import Preferences\n", "").replace("import UIKit\n", "")
start = source.index("  private static let model: NSManagedObjectModel = {")
end = source.index("\n  private let operationQueue:", start)
source = source[:start] + "  private static let model = makeProfileTestModel()\n" + source[end:]
source, count = re.subn(
    r"(?m)^\s*let completeProtection = FileProtectionType\.completeUntilFirstUserAuthentication as NSObject\n"
    r"\s*\w+\.setOption\(completeProtection, forKey: NSPersistentStoreFileProtectionKey\)\n",
    "\n", source,
)
if count != 2:
    raise SystemExit("Could not adapt iOS file protection for the in-memory macOS test")
(scratch / "DataController.swift").write_text(source)
(scratch / "InMemoryDataController.swift").write_text(
    (models / "InMemoryDataController.swift").read_text().replace("import UIKit\n", "")
)
for filename in ["SessionTab.swift", "SessionTabGroup.swift", "SessionWindow.swift"]:
    (scratch / filename).write_text((models / filename).read_text().replace("import UIKit\n", ""))
PY

xcrun momc "$core/ios/brave-ios/Sources/Data/models/Model.xcdatamodeld/Model37.xcdatamodel" \
  "$scratch/Model.mom"

swiftc -parse-as-library -module-name Data -I "$scratch" -L "$scratch" -lShared \
  "$scratch/DataController.swift" "$scratch/InMemoryDataController.swift" \
  "$core/ios/brave-ios/Sources/Data/models/CRUDProtocols.swift" \
  "$scratch/SessionTab.swift" "$scratch/SessionTabGroup.swift" "$scratch/SessionWindow.swift" \
  "$scratch/ImageSupport.swift" \
  "$scratch/LoggingSupport.swift" "$here/MacDataControllerTests.swift" \
  -o "$scratch/profile-data"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" \
  "$scratch/profile-data" "$scratch" "$scratch/Model.mom"
