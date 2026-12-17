#!/bin/bash
set -euo pipefail
core="${1:?Pass the prepared Brave Core directory}"
here="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
df -h "$scratch"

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

swiftc -parse-as-library \
  "$here/../overlay/ios/brave-ios/Sources/Shared/MobileProfiles.swift" \
  "$here/../overlay/ios/brave-ios/Sources/Shared/ProfileSwitchCoordinator.swift" \
  "$here/ProfileSwitchCoordinatorTests.swift" -o "$scratch/profile-switch"
"$scratch/profile-switch"

swiftc -parse-as-library -I "$scratch" -L "$scratch" -lShared \
  "$core/ios/brave-ios/Sources/Preferences/Preferences.swift" \
  "$scratch/LoggingSupport.swift" "$here/ProfilePreferencesTests.swift" \
  -o "$scratch/profile-preferences"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-preferences"

# Exercise the production quick-search mutations against two preference stores.
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
source = (core / "ios/brave-ios/Sources/Brave/Frontend/Browser/Search/QuickSearch/QuickSearchOrder.swift").read_text()
start = source.index("extension QuickSearchItemID {")
(scratch / "QuickSearchFixture.swift").write_text("import Foundation\nimport Shared\n" + source[start:])
engines = (core / "ios/brave-ios/Sources/Brave/Frontend/Browser/Search/SearchEngines.swift").read_text()
start = engines.index("  private func preference<T:")
end = engines.index("\n  public var isBraveSearchDefaultRegion", start)
(scratch / "SearchPreferenceFixture.swift").write_text(
    "import Foundation\nimport Shared\nfinal class SearchPreferenceFixture {\n"
    + "  private let mobileProfile: MobileProfile\n"
    + "  init(profile: MobileProfile) { mobileProfile = profile }\n"
    + engines[start:end] + "\n"
    + "  func setName(_ name: String) { setPreference(Preferences.Search.defaultEngineName, name) }\n"
    + "  func name() -> String? { preference(Preferences.Search.defaultEngineName) }\n}\n"
)
PY
swiftc -parse-as-library -I "$scratch" -L "$scratch" -lShared \
  "$core/ios/brave-ios/Sources/Preferences/Preferences.swift" \
  "$scratch/LoggingSupport.swift" "$scratch/QuickSearchFixture.swift" "$scratch/SearchPreferenceFixture.swift" \
  "$here/MacQuickSearchProfileTests.swift" -o "$scratch/profile-quick-search"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-quick-search"

# Exercise the production keychain methods with a fake keychain and two profiles.
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
wallet = core / "ios/brave-ios/Sources/BraveWallet"
keychain = (wallet / "Keychain.swift").read_text()
protocol = keychain[keychain.index("public protocol KeychainType:"):keychain.index("\n\npublic class Keychain:")]
source = (wallet / "Crypto/Stores/KeyringStore.swift").read_text()
assignment = "self.passwordKeychainKey = mobileProfile.walletPasswordKey"
if source.count(assignment) != 1:
    raise SystemExit("Could not find the profile-bound keychain initializer")
start = source.index("  // MARK: - Keychain")
end = source.index("\n}\n\nextension KeyringStore:", start)
methods = source[start:end]
(scratch / "WalletKeyringFixture.swift").write_text(
    "import Foundation\nimport Security\nimport Shared\n" + protocol + "\n"
    + "final class WalletKeyringFixture {\n"
    + "  private let keychain: KeychainType\n"
    + "  private let passwordKeychainKey: String\n"
    + "  init(keychain: KeychainType, mobileProfile: MobileProfile) {\n"
    + "    self.keychain = keychain\n    " + assignment + "\n  }\n"
    + methods + "\n}\n"
)
PY
swiftc -parse-as-library -I "$scratch" -L "$scratch" -lShared \
  "$scratch/WalletKeyringFixture.swift" "$here/MacWalletProfileTests.swift" \
  -o "$scratch/profile-wallet"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-wallet"

# Exercise the real wallet request registries with separate profile stores.
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
wallet = core / "ios/brave-ios/Sources/BraveWallet"
for name in ["WalletProviderPermissionRequestsManager.swift", "WalletProviderAccountCreationManager.swift"]:
    source = (wallet / name).read_text()
    source = source.replace("import BraveCore\n", "").replace("import Data\n", "")
    (scratch / name).write_text(source)
PY
swiftc -parse-as-library -I "$scratch" -L "$scratch" -lShared \
  "$scratch/WalletProviderPermissionRequestsManager.swift" \
  "$scratch/WalletProviderAccountCreationManager.swift" \
  "$here/MacWalletRequestSupport.swift" "$here/MacWalletRequestTests.swift" \
  -o "$scratch/profile-wallet-requests"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-wallet-requests"

# Compile the actual profile loader methods against a controllable manager.
python3 - "$core" "$here" "$scratch" <<'PY'
from pathlib import Path
import sys

core, here, scratch = map(Path, sys.argv[1:])
source = (core / "ios/app/brave_core_main.mm").read_text()
start = source.index("- (void)loadProfileWithIdentifier:")
end = source.index("\n#pragma mark -", start)
template = (here / "MacProfileLoaderTests.mm").read_text()
marker = "// PROFILE_LOADER_METHODS"
if template.count(marker) != 1:
    raise SystemExit("Could not find the profile loader test marker")
(scratch / "MacProfileLoaderTests.mm").write_text(template.replace(marker, source[start:end]))
PY
xcrun clang++ -std=c++17 -fobjc-arc -fblocks -framework Foundation \
  "$scratch/MacProfileLoaderTests.mm" -o "$scratch/profile-loader"
"$scratch/profile-loader"

# Type-check the Objective-C profile loader interface as imported by iOS Swift.
mkdir "$scratch/ProfileLoaderBridge"
cp "$core/ios/app/brave_core_main.h" "$core/ios/app/brave_core_switches.h" \
  "$scratch/ProfileLoaderBridge/"
cat > "$scratch/ProfileLoaderBridge/bridge.h" <<'OBJC'
#import <Foundation/Foundation.h>
@interface BraveProfileController : NSObject @end
#import "brave_core_main.h"
OBJC
cat > "$scratch/ProfileLoaderBridge/module.modulemap" <<'MODULE'
module ProfileLoaderBridge {
  header "bridge.h"
  export *
}
MODULE
ios_sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun swiftc -typecheck -swift-version 5 -target arm64-apple-ios17.0 -sdk "$ios_sdk" \
  -I "$scratch/ProfileLoaderBridge" "$here/ProfileLoaderBridgeCheck.swift"

# Type-check the production scene-switch backend against the real iOS UIKit API.
python3 - "$core" "$here" "$scratch" <<'PY'
from pathlib import Path
import sys

core, here, scratch = map(Path, sys.argv[1:])
source = (core / "ios/brave-ios/App/iOS/Delegates/SceneDelegate.swift").read_text()
start = source.index("@MainActor\nprivate final class LiveProfileBackend:")
end = source.index("\nextension UIWindowScene {", start)
(scratch / "LiveProfileBackend.swift").write_text("import Foundation\nimport UIKit\n" + source[start:end])
support = (here / "LiveProfileBackendSupport.swift").read_text()
support = support[:support.index("@MainActor class UIViewController")]
support += (here / "IOSLiveProfileBackendSupport.swift").read_text()
(scratch / "IOSLiveProfileBackendSupport.swift").write_text(support)
PY
xcrun swiftc -typecheck -swift-version 5 -target arm64-apple-ios17.0 -sdk "$ios_sdk" \
  "$scratch/IOSLiveProfileBackendSupport.swift" \
  "$here/../overlay/ios/brave-ios/Sources/Shared/ProfileSwitchCoordinator.swift" \
  "$scratch/LiveProfileBackend.swift"

# Compile the actual SwiftUI profile selector and its caller as separate files.
mkdir "$scratch/ios-modules"
cat > "$scratch/IOSBraveCoreSupport.swift" <<'SWIFT'
import Foundation
public enum BraveCoreMain {
  public static func removeMobileProfile(_ id: UUID) -> Bool { true }
}
SWIFT
cat > "$scratch/IOSBraveWalletSupport.swift" <<'SWIFT'
public final class Keychain {
  public init() {}
  public func resetPasswordInKeychain(key: String) {}
}
SWIFT
cat > "$scratch/IOSProfileViewCaller.swift" <<'SWIFT'
import Foundation
import Shared
import SwiftUI
extension Bundle { static let module = Bundle.main }
@MainActor func makeProfileView(action: @escaping ProfileSwitchAction) -> some View {
  MobileProfilesView(switchProfile: action)
}
SWIFT
for module in BraveCore BraveWallet; do
  xcrun swiftc -emit-module -parse-as-library -swift-version 5 -target arm64-apple-ios17.0 \
    -sdk "$ios_sdk" -module-name "$module" "$scratch/IOS${module}Support.swift" \
    -emit-module-path "$scratch/ios-modules/$module.swiftmodule"
done
xcrun swiftc -emit-module -parse-as-library -swift-version 5 -target arm64-apple-ios17.0 \
  -sdk "$ios_sdk" -module-name Shared \
  "$here/../overlay/ios/brave-ios/Sources/Shared/MobileProfiles.swift" \
  "$here/../overlay/ios/brave-ios/Sources/Shared/ProfileSwitchCoordinator.swift" \
  -emit-module-path "$scratch/ios-modules/Shared.swiftmodule"
xcrun swiftc -typecheck -swift-version 5 -target arm64-apple-ios17.0 -sdk "$ios_sdk" \
  -I "$scratch/ios-modules" "$scratch/IOSProfileViewCaller.swift" \
  "$here/../overlay/ios/brave-ios/Sources/Brave/Frontend/Settings/MobileProfilesView.swift"

# Exercise per-profile WebKit configurations and in-memory private stores.
cat > "$scratch/BraveCoreSupport.swift" <<'SWIFT'
public struct FeatureFlag {
  public var enabled: Bool { false }
}
public enum FeatureList {
  public static let kUseProfileWebViewConfiguration = FeatureFlag()
}
SWIFT
cat > "$scratch/BraveSharedSupport.swift" <<'SWIFT'
import Foundation
public extension URL {
  var baseDomain: String? { host }
}
SWIFT
swiftc -emit-module -emit-library -module-name BraveCore "$scratch/BraveCoreSupport.swift" \
  -emit-module-path "$scratch/BraveCore.swiftmodule" -o "$scratch/libBraveCore.dylib"
swiftc -emit-module -emit-library -module-name BraveShared "$scratch/BraveSharedSupport.swift" \
  -emit-module-path "$scratch/BraveShared.swiftmodule" -o "$scratch/libBraveShared.dylib"
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
source = (core / "ios/brave-ios/Sources/Brave/Frontend/Browser/TabManager.swift").read_text()
start = source.index("  static func mobileProfileStore(")
end = source.index("\n  static var activeProfileStore:", start)
(scratch / "WebKitSupport.swift").write_text(
    "import Foundation\nimport Shared\nimport WebKit\n"
    + "extension WKWebsiteDataStore {\n" + source[start:end] + "\n}\n"
    + "extension WKWebViewConfiguration { func prepareBraveConfiguration() {} }\n"
)
PY
swiftc -swift-version 5 -parse-as-library -I "$scratch" -L "$scratch" -lShared -lBraveCore \
  "$here/../overlay/ios/brave-ios/Sources/Brave/Frontend/Browser/ProfileWebKitState.swift" \
  "$scratch/WebKitSupport.swift" "$here/MacProfileWebKitTests.swift" \
  -o "$scratch/profile-webkit"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$scratch/profile-webkit"

# Check that the production script-manager registry uses the original profile.
python3 - "$core" "$scratch" <<'PY'
from pathlib import Path
import sys

core, scratch = map(Path, sys.argv[1:])
source = (core / "ios/brave-ios/Sources/Brave/Frontend/Browser/UserScriptManager.swift").read_text()
start = source.index("  private static var profileManagers:")
end = source.index("  static let securityToken", start)
(scratch / "UserScriptManagerFixture.swift").write_text(
    "import Foundation\nclass UserScriptManager {\n" + source[start:end]
    + "  private var profileName = \"Default\"\n  var isWalletCreated = false\n}\n"
)
PY
swiftc -parse-as-library "$scratch/UserScriptManagerFixture.swift" \
  "$here/MacUserScriptProfileTests.swift" -o "$scratch/profile-scripts"
"$scratch/profile-scripts"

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
if count != 3:
    raise SystemExit("Could not adapt iOS file protection for the in-memory macOS test")
(scratch / "DataController.swift").write_text(source)
(scratch / "InMemoryDataController.swift").write_text(
    (models / "InMemoryDataController.swift").read_text().replace("import UIKit\n", "")
)
for filename in ["SessionTab.swift", "SessionTabGroup.swift", "SessionWindow.swift"]:
    (scratch / filename).write_text((models / filename).read_text().replace("import UIKit\n", ""))
(scratch / "RecentSearches.swift").write_text(
    (models / "RecentSearches.swift").read_text().replace("import Shared\n", "import Shared\nimport BraveShared\n")
)
domain = (models / "Domain.swift").read_text()
start = domain.index("  public class func frc(")
end = domain.index("\n  public class func getOrCreate(", start)
wallet_start = domain.index("  public class func setWalletPermissions(")
wallet_end = domain.index("\n  public func walletPermissions(for coin:", wallet_start)
internal_start = domain.index("  private static func walletPermissionKey(")
internal_end = domain.index("\n  @MainActor public class func allDomainsWithEx", internal_start)
(scratch / "DomainFixture.swift").write_text(
    "import CoreData\nimport Foundation\n"
    + "struct URLOrigin { let serialized: String?; init(url: URL) {\n"
    + "  if let scheme = url.scheme, let host = url.host { serialized = scheme + \"://\" + host }\n"
    + "  else { serialized = nil }\n} }\n"
    + "public final class Domain: NSManagedObject, CRUD {\n"
    + "  @NSManaged var url: String?\n"
    + "  @NSManaged var wallet_permittedAccounts: String?\n"
    + "  @NSManaged var wallet_solanaPermittedAcccounts: String?\n"
    + "  @NSManaged var wallet_cardanoPermittedAccounts: String?\n"
    + "  static func entity(_ context: NSManagedObjectContext) -> NSEntityDescription {\n"
    + "    NSEntityDescription.entity(forEntityName: \"Domain\", in: context)!\n  }\n"
    + "  enum SaveStrategy { case persistentStore }\n"
    + "  static func getOrCreateInternal(_ url: URL, context: NSManagedObjectContext,\n"
    + "    saveStrategy: SaveStrategy, key: String?) -> Domain {\n"
    + "    let request = NSFetchRequest<Domain>(entityName: \"Domain\")\n"
    + "    request.predicate = NSPredicate(format: \"url == %@\", key ?? \"\")\n"
    + "    if let existing = try? context.fetch(request).first { return existing }\n"
    + "    let result = Domain(entity: entity(context), insertInto: context)\n"
    + "    result.url = key; return result\n  }\n"
    + domain[start:end] + "\n" + domain[wallet_start:wallet_end] + "\n"
    + domain[internal_start:internal_end] + "\n}\n"
)
PY

xcrun momc "$core/ios/brave-ios/Sources/Data/models/Model.xcdatamodeld/Model37.xcdatamodel" \
  "$scratch/Model.mom"

swiftc -parse-as-library -module-name Data -I "$scratch" -L "$scratch" -lShared -lBraveShared -lBraveCore \
  "$scratch/DataController.swift" "$scratch/InMemoryDataController.swift" \
  "$core/ios/brave-ios/Sources/Data/models/CRUDProtocols.swift" \
  "$scratch/SessionTab.swift" "$scratch/SessionTabGroup.swift" "$scratch/SessionWindow.swift" \
  "$scratch/DomainFixture.swift" \
  "$here/MacWalletAssetSupport.swift" \
  "$core/ios/brave-ios/Sources/Data/models/WalletUserAsset.swift" \
  "$core/ios/brave-ios/Sources/Data/models/WalletUserAssetGroup.swift" \
  "$core/ios/brave-ios/Sources/Data/models/WalletUserAssetBalance.swift" \
  "$scratch/RecentSearches.swift" \
  "$core/ios/brave-ios/Sources/Data/models/RecentlyClosed.swift" \
  "$scratch/ImageSupport.swift" \
  "$scratch/LoggingSupport.swift" "$here/MacDataControllerTests.swift" \
  -o "$scratch/profile-data"
DYLD_LIBRARY_PATH="$scratch${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" \
  "$scratch/profile-data" "$scratch" "$scratch/Model.mom"
