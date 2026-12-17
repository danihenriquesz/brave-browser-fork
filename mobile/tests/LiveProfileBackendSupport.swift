// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

public struct MobileProfile: Equatable, Sendable {
  let id: UUID?
  let name: String
}

struct MobileProfiles {
  var profiles: [MobileProfile]
  var selectedID: UUID?
  mutating func select(_ id: UUID?) throws {
    guard profiles.contains(where: { $0.id == id }) else { throw TestError.failed }
    selectedID = id
  }
}

enum TestError: Error { case failed }

@MainActor enum BrowserProfileSession {
  static var current = MobileProfile(id: nil, name: "Personal")
  static var catalog = MobileProfiles(profiles: [current], selectedID: nil)
  static var failSave = false
  static func read() throws -> MobileProfiles { catalog }
  static func save(_ value: MobileProfiles) throws {
    if failSave { throw TestError.failed }
    catalog = value
  }
  static func setCurrent(_ profile: MobileProfile) { current = profile }
}

@MainActor final class BraveProfileController {
  let id: UUID?
  init(id: UUID?) { self.id = id }
}

@MainActor final class BraveCoreMain {
  private var controllers: [String: BraveProfileController] = [:]
  var currentID: UUID?
  init(profile: MobileProfile) {
    currentID = profile.id
    controllers[SceneDelegate.profileKey(profile)] = BraveProfileController(id: profile.id)
  }
  func prepareMobileProfile(identifier: UUID?) async -> BraveProfileController? {
    let key = identifier?.uuidString ?? "Default"
    if let controller = controllers[key] { return controller }
    let controller = BraveProfileController(id: identifier)
    controllers[key] = controller
    return controller
  }
  func activatePreparedMobileProfile(identifier: UUID?) -> Bool {
    guard controllers[identifier?.uuidString ?? "Default"] != nil else { return false }
    currentID = identifier
    return true
  }
  var initialController: BraveProfileController { controllers["Default"]! }
}

@MainActor class DataController {
  static var shared = DataController(profile: BrowserProfileSession.current)
  static var sharedInMemory = DataController(profile: BrowserProfileSession.current)
  let profile: MobileProfile
  required init(profile: MobileProfile) { self.profile = profile }
  func prepareForProfileSwitch() async throws {}
  func flushPendingWrites() async {}
}

@MainActor final class InMemoryDataController: DataController {}
@MainActor final class FeedDataSource {}
@MainActor final class SearchEngines {
  func loadSearchEngines() async {}
  func searchEngineSetup() {}
}
@MainActor final class LegacyBrowserProfile {
  let mobileProfile: MobileProfile
  let searchEngines = SearchEngines()
  init(mobileProfile: MobileProfile) { self.mobileProfile = mobileProfile }
}

@MainActor enum Preferences {
  static var activeID: UUID?
  static var failID: UUID?
  struct StringOption { func read(for profile: MobileProfile) throws -> String? { nil } }
  enum Search { static let defaultEngineName = StringOption() }
  static func activateProfile(_ profile: MobileProfile) throws {
    if let failID, profile.id == failID { throw TestError.failed }
    activeID = profile.id
  }
}

@MainActor struct ProfileState {
  let controller: BraveProfileController
  init(profileController: BraveProfileController) { controller = profileController }
}

@MainActor final class AppState {
  static let shared = AppState()
  let braveCore = BraveCoreMain(profile: BrowserProfileSession.current)
  var profile = LegacyBrowserProfile(mobileProfile: BrowserProfileSession.current)
  var newsFeedDataSource = FeedDataSource()
  func activateProfile(_ profile: LegacyBrowserProfile, feed: FeedDataSource) {
    self.profile = profile
    newsFeedDataSource = feed
  }
}

@MainActor class UIViewController {
  func dismiss(animated: Bool) {}
}
@MainActor final class BrowserViewController: UIViewController {
  let windowId = UUID()
  var regularTab = ""
  var privateTab = ""
  var onPrepare: (() -> Void)?
  func prepareForProfileSwitch() async { onPrepare?() }
}
@MainActor final class UINavigationController: UIViewController {
  let viewControllers: [UIViewController]
  init(browser: BrowserViewController) { viewControllers = [browser] }
}
@MainActor final class UIWindow {
  var rootViewController: UIViewController?
  var isUserInteractionEnabled = true
}
final class NSUserActivity {
  let windowID: String
  init(windowID: String) { self.windowID = windowID }
}
@MainActor final class UISceneSession {
  weak var scene: UIWindowScene?
  var userInfo: [String: Any]?
}
@MainActor final class UIWindowScene {
  var delegate: AnyObject?
  let session = UISceneSession()
  var userActivity: NSUserActivity?
  init() { session.scene = self }
}
@MainActor final class UIApplication {
  static let shared = UIApplication()
  var connectedScenes: [UIWindowScene] = []
}
@MainActor final class CarplayTemplateApplicationSceneDelegate {}

@MainActor final class SceneDelegate {
  static var profileState: ProfileState?
  var window: UIWindow?
  private var roots: [String: UINavigationController] = [:]
  static func profileKey(_ profile: MobileProfile) -> String { profile.id?.uuidString ?? "Default" }
  func retain(_ root: UINavigationController, for profile: MobileProfile) {
    roots[Self.profileKey(profile)] = root
  }
  func rootForProfile(
    _ profile: MobileProfile, controller: BraveProfileController, state: ProfileState
  ) throws -> UINavigationController {
    let key = Self.profileKey(profile)
    if let root = roots[key] { return root }
    let root = UINavigationController(browser: BrowserViewController())
    roots[key] = root
    return root
  }
}

@MainActor enum BrowserState {
  static func setWindowId(for session: UISceneSession, windowId: String) {
    session.userInfo = ["WindowID": windowId]
  }
  static func userActivity(for windowId: String) -> NSUserActivity { NSUserActivity(windowID: windowId) }
}
@MainActor final class PlaylistCoordinator {
  static let shared = PlaylistCoordinator()
  var browserController: BrowserViewController?
}
