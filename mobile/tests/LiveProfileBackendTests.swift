// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

@main struct LiveProfileBackendTests {
  @MainActor static func main() async throws {
    let personal = BrowserProfileSession.current
    let work = MobileProfile(id: UUID(), name: "Work")
    BrowserProfileSession.catalog.profiles.append(work)
    let app = AppState.shared
    let controller = app.braveCore.initialController
    let profileState = ProfileState(profileController: controller)
    SceneDelegate.profileState = profileState

    let scene = UIWindowScene()
    let delegate = SceneDelegate()
    let window = UIWindow()
    let originalBrowser = BrowserViewController()
    originalBrowser.regularTab = "unsaved form"
    originalBrowser.privateTab = "private session"
    let originalRoot = UINavigationController(browser: originalBrowser)
    window.rootViewController = originalRoot
    delegate.window = window
    delegate.retain(originalRoot, for: personal)
    scene.delegate = delegate
    scene.session.userInfo = ["WindowID": originalBrowser.windowId.uuidString]
    let secondScene = UIWindowScene()
    let secondDelegate = SceneDelegate()
    let secondWindow = UIWindow()
    let secondBrowser = BrowserViewController()
    secondBrowser.regularTab = "another window"
    let secondRoot = UINavigationController(browser: secondBrowser)
    secondWindow.rootViewController = secondRoot
    secondDelegate.window = secondWindow
    secondDelegate.retain(secondRoot, for: personal)
    secondScene.delegate = secondDelegate
    secondScene.session.userInfo = ["WindowID": secondBrowser.windowId.uuidString]
    UIApplication.shared.connectedScenes = [scene, secondScene]

    let backend = LiveProfileBackend(
      profile: personal, profileController: controller, profileState: profileState
    )
    let coordinator = ProfileSwitchCoordinator(activeProfile: personal, backend: backend)
    try await coordinator.switchProfile(to: work)
    guard let workRoot = window.rootViewController as? UINavigationController,
      let workBrowser = workRoot.viewControllers.first as? BrowserViewController else {
      preconditionFailure("No target browser window")
    }
    precondition(workRoot !== originalRoot)
    let secondWorkRoot = secondWindow.rootViewController as! UINavigationController
    precondition(secondWorkRoot !== secondRoot)
    precondition(BrowserProfileSession.current.id == work.id && app.braveCore.currentID == work.id)
    precondition(BrowserProfileSession.catalog.selectedID == work.id)
    precondition(DataController.shared.profile.id == work.id)
    workBrowser.regularTab = "work draft"

    try await coordinator.switchProfile(to: personal)
    precondition(window.rootViewController === originalRoot)
    precondition(secondWindow.rootViewController === secondRoot)
    precondition(originalBrowser.regularTab == "unsaved form")
    precondition(originalBrowser.privateTab == "private session")
    precondition(secondBrowser.regularTab == "another window")
    precondition(BrowserProfileSession.catalog.selectedID == nil)

    Preferences.failID = work.id
    do {
      try await coordinator.switchProfile(to: work)
      preconditionFailure("A failed preferences activation was accepted")
    } catch {
      precondition(window.rootViewController === originalRoot)
      precondition(secondWindow.rootViewController === secondRoot)
      precondition(BrowserProfileSession.current.id == personal.id)
      precondition(app.braveCore.currentID == personal.id)
      precondition(window.isUserInteractionEnabled && secondWindow.isUserInteractionEnabled)
      precondition(!coordinator.needsRecovery)
    }
    Preferences.failID = nil
    BrowserProfileSession.failSave = true
    do {
      try await coordinator.switchProfile(to: work)
      preconditionFailure("A failed catalogue save was accepted")
    } catch {
      precondition(window.rootViewController === originalRoot)
      precondition(secondWindow.rootViewController === secondRoot)
      precondition(BrowserProfileSession.current.id == personal.id)
      precondition(DataController.shared.profile.id == personal.id)
      precondition(window.isUserInteractionEnabled)
      precondition(!coordinator.needsRecovery)
    }
    BrowserProfileSession.failSave = false
    try await coordinator.switchProfile(to: work)
    precondition(window.rootViewController === workRoot)
    precondition(secondWindow.rootViewController === secondWorkRoot)
    precondition(workBrowser.regularTab == "work draft")
    print("Live windows and tabs survive profile switches and failed persistence")
  }
}
