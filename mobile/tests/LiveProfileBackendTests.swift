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
    UIApplication.shared.connectedScenes = [scene]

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
    precondition(BrowserProfileSession.current.id == work.id && app.braveCore.currentID == work.id)
    precondition(BrowserProfileSession.catalog.selectedID == work.id)
    precondition(DataController.shared.profile.id == work.id)
    workBrowser.regularTab = "work draft"

    try await coordinator.switchProfile(to: personal)
    precondition(window.rootViewController === originalRoot)
    precondition(originalBrowser.regularTab == "unsaved form")
    precondition(originalBrowser.privateTab == "private session")
    precondition(BrowserProfileSession.catalog.selectedID == nil)

    BrowserProfileSession.failSave = true
    do {
      try await coordinator.switchProfile(to: work)
      preconditionFailure("A failed catalogue save was accepted")
    } catch {
      precondition(window.rootViewController === originalRoot)
      precondition(BrowserProfileSession.current.id == personal.id)
      precondition(DataController.shared.profile.id == personal.id)
      precondition(window.isUserInteractionEnabled)
      precondition(!coordinator.needsRecovery)
    }
    BrowserProfileSession.failSave = false
    try await coordinator.switchProfile(to: work)
    precondition(window.rootViewController === workRoot)
    precondition(workBrowser.regularTab == "work draft")
    print("Live windows and tabs survive profile switches and failed persistence")
  }
}
