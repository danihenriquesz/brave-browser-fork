#!/bin/bash
set -euo pipefail
core="${1:?Pass the prepared Brave Core directory}"
here="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

# Linux Swift lacks Combine, Objective-C KVC and Apple's logging module. These
# minimal adapters let the real preference implementation run on the CI host.
cat > "$scratch/Combine.swift" <<'SWIFT'
public protocol ObservableObject: AnyObject {}
@propertyWrapper public struct Published<Value> {
  public var wrappedValue: Value
  public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
SWIFT
cat > "$scratch/SharedSupport.swift" <<'SWIFT'
public enum AppInfo {
  public static let sharedContainerIdentifier = "brave.profile.preferences.tests"
}
public final class WeakList<T> {
  private var values: [T] = []
  public init() {}
  public func insert(_ value: T) { values.append(value) }
  public func forEach(_ body: (T) -> Void) { values.forEach(body) }
}
SWIFT
cat > "$scratch/PlatformSupport.swift" <<'SWIFT'
import Foundation
extension UserDefaults {
  func value(forKey key: String) -> Any? { object(forKey: key) }
  func setValue(_ value: Any?, forKey key: String) { set(value, forKey: key) }
}
struct Logger {
  static var module: Logger { Logger() }
  func error(_ message: String) {}
}
SWIFT
sed '/^import os\.log$/d; s/^@objc public protocol/public protocol/' \
  "$core/ios/brave-ios/Sources/Preferences/Preferences.swift" > "$scratch/Preferences.swift"

swiftc -emit-module -emit-library -module-name Combine "$scratch/Combine.swift" \
  -emit-module-path "$scratch/Combine.swiftmodule" \
  -o "$scratch/libCombine.so"
swiftc -emit-module -emit-library -module-name Shared \
  "$core/ios/brave-ios/Sources/Shared/MobileProfiles.swift" "$scratch/SharedSupport.swift" \
  -emit-module-path "$scratch/Shared.swiftmodule" \
  -o "$scratch/libShared.so"
swiftc -parse-as-library -I "$scratch" -L "$scratch" -lCombine -lShared \
  "$scratch/Preferences.swift" "$scratch/PlatformSupport.swift" \
  "$here/ProfilePreferencesTests.swift" -o "$scratch/profile-preferences"
LD_LIBRARY_PATH="$scratch${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" "$scratch/profile-preferences"
