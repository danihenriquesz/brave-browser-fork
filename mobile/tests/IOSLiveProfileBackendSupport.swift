import UIKit

@MainActor final class BrowserViewController: UIViewController {
  let windowId = UUID()
  func prepareForProfileSwitch() async {}
}
@MainActor final class CarplayTemplateApplicationSceneDelegate: UIResponder, UISceneDelegate {}
@MainActor final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  static var profileState: ProfileState?
  var window: UIWindow?
  static func profileKey(_ profile: MobileProfile) -> String { profile.id?.uuidString ?? "Default" }
  func rootForProfile(
    _ profile: MobileProfile, controller: BraveProfileController, state: ProfileState
  ) throws -> UINavigationController {
    UINavigationController(rootViewController: BrowserViewController())
  }
}
@MainActor enum BrowserState {
  static func setWindowId(for session: UISceneSession, windowId: String) {}
  static func userActivity(for windowId: String) -> NSUserActivity {
    NSUserActivity(activityType: "test")
  }
}
@MainActor final class PlaylistCoordinator {
  static let shared = PlaylistCoordinator()
  var browserController: BrowserViewController?
}
