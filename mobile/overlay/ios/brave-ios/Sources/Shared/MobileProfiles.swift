// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A display name is never part of a path. A nil ID keeps every existing Default path.
public struct MobileProfile: Codable, Equatable, Identifiable, Sendable {
  public let id: UUID?
  public fileprivate(set) var name: String

  public var databaseName: String {
    guard let id else { return "Brave.sqlite" }
    return "Brave-\(id.uuidString.lowercased()).sqlite"
  }

  public var searchEnginesURL: URL? {
    guard let id else { return nil }
    return BrowserProfileSession.catalogueURL.deletingLastPathComponent()
      .appendingPathComponent("customEngines-" + id.uuidString.lowercased() + ".plist")
  }

  public var walletPasswordKey: String {
    guard let id else { return "brave-wallet-password" }
    return "brave-wallet-password-" + id.uuidString.lowercased()
  }

  public var defaultsSuite: String? {
    id.map { Self.defaultsSuite(for: $0) }
  }

  public static func defaultsSuite(for id: UUID) -> String {
    "brave.mobile.profile." + id.uuidString.lowercased()
  }
}

public struct MobileProfiles: Codable, Equatable, Sendable {
  public enum Failure: Error { case invalidName, duplicateName, invalidProfile, protectedProfile }

  public private(set) var profiles: [MobileProfile]
  public private(set) var selectedID: UUID?

  public init(personal: String) {
    profiles = [MobileProfile(id: nil, name: personal)]
  }

  public var selection: MobileProfile {
    profiles.first { $0.id == selectedID } ?? profiles[0]
  }

  private func checkedName(_ input: String, except: MobileProfile? = nil) throws -> String {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...40).contains(name.count),
      name.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .control && !$0.properties.isBidiControl })
    else { throw Failure.invalidName }
    guard !profiles.contains(where: {
      $0 != except && $0.name.caseInsensitiveCompare(name) == .orderedSame
    }) else { throw Failure.duplicateName }
    return name
  }

  @discardableResult
  public mutating func add(_ input: String) throws -> MobileProfile {
    let profile = MobileProfile(id: UUID(), name: try checkedName(input))
    profiles.append(profile)
    return profile
  }

  public mutating func rename(_ id: UUID?, to input: String) throws {
    guard let index = profiles.firstIndex(where: { $0.id == id })
    else { throw Failure.invalidProfile }
    let name = try checkedName(input, except: profiles[index])
    profiles[index].name = name
  }

  public mutating func select(_ id: UUID?) throws {
    guard profiles.contains(where: { $0.id == id }) else { throw Failure.invalidProfile }
    selectedID = id
  }

  public mutating func remove(_ id: UUID?, runningID: UUID?) throws {
    guard let id, id != runningID, id != selectedID else { throw Failure.protectedProfile }
    guard let index = profiles.firstIndex(where: { $0.id == id })
    else { throw Failure.invalidProfile }
    profiles.remove(at: index)
  }

  public static func restore(_ data: Data) throws -> Self {
    let value = try JSONDecoder().decode(Self.self, from: data)
    guard !value.profiles.isEmpty, value.profiles[0].id == nil,
      Set(value.profiles.map(\.id)).count == value.profiles.count,
      value.profiles.contains(where: { $0.id == value.selectedID })
    else { throw Failure.invalidProfile }
    for profile in value.profiles {
      guard try value.checkedName(profile.name, except: profile) == profile.name
      else { throw Failure.invalidName }
    }
    return value
  }
}

/// Keeps each scene's window ID for every profile while retaining legacy scene metadata.
public enum ProfileWindowMapping {
  private static let profileKey = "BraveProfileID"
  private static let windowKey = "WindowID"
  private static let windowsKey = "BraveProfileWindows"

  private static func identifier(_ profile: MobileProfile) -> String {
    profile.id?.uuidString ?? "Default"
  }

  public static func windowID(in info: [String: Any], for profile: MobileProfile) -> String? {
    let key = identifier(profile)
    if let windows = info[windowsKey] as? [String: String], let window = windows[key] {
      return window
    }
    guard (info[profileKey] as? String ?? "Default") == key else { return nil }
    return info[windowKey] as? String
  }

  public static func assigning(
    windowID: String,
    to profile: MobileProfile,
    in info: [String: Any]
  ) -> [String: Any] {
    var result = info
    var windows = info[windowsKey] as? [String: String] ?? [:]
    if let legacyWindow = info[windowKey] as? String {
      let legacyProfile = info[profileKey] as? String ?? "Default"
      if windows[legacyProfile] == nil { windows[legacyProfile] = legacyWindow }
    }
    let key = identifier(profile)
    windows[key] = windowID
    result[windowsKey] = windows
    result[profileKey] = key
    result[windowKey] = windowID
    return result
  }
}

/// One snapshot for every window, WebKit store and Core Data context in this process.
public enum BrowserProfileSession {
  public static let catalogueURL = FileManager.default.urls(
    for: .applicationSupportDirectory, in: .userDomainMask
  )[0].appendingPathComponent("BraveMobileProfiles.json")

  public static func read(from url: URL = catalogueURL) throws -> MobileProfiles {
    guard FileManager.default.fileExists(atPath: url.path) else {
      return MobileProfiles(personal: Locale.preferredLanguages.first?.hasPrefix("pt") == true
        ? "Pessoal" : "Personal")
    }
    return try MobileProfiles.restore(Data(contentsOf: url))
  }

  public static func save(_ value: MobileProfiles, to url: URL = catalogueURL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true
    )
    try JSONEncoder().encode(value).write(to: url, options: .atomic)
  }

  // Never rewrite an unreadable catalogue. The settings editor also refuses to edit it.
  private static var runningProfile =
    (try? read())?.selection ?? MobileProfiles(personal: "Personal").selection
  private static let runningProfileLock = NSLock()

  public static var current: MobileProfile {
    runningProfileLock.lock()
    defer { runningProfileLock.unlock() }
    return runningProfile
  }

  /// Changes the process snapshot after the profile switch has succeeded.
  public static func setCurrent(_ profile: MobileProfile) {
    precondition(Thread.isMainThread)
    runningProfileLock.lock()
    runningProfile = profile
    runningProfileLock.unlock()
  }
}
