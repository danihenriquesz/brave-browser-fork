// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import Foundation
import Shared
import WebKit

/// WebKit configurations and private data are shared only among one profile's windows.
final class ProfileWebKitState {
  private static var profiles: [String: ProfileWebKitState] = [:]

  static func shared(for profile: MobileProfile) -> ProfileWebKitState {
    assert(Thread.isMainThread)
    let key = profile.id?.uuidString ?? "Default"
    if let state = profiles[key] { return state }
    let state = ProfileWebKitState(profile: profile)
    profiles[key] = state
    return state
  }

  let websiteDataStore: WKWebsiteDataStore
  private var privateDataStore: WKWebsiteDataStore?
  private(set) lazy var defaultConfiguration = makeConfiguration(isPrivate: false)
  private(set) lazy var privateConfiguration = makeConfiguration(isPrivate: true)

  private init(profile: MobileProfile) {
    websiteDataStore = WKWebsiteDataStore.mobileProfileStore(profile)
  }

  func nonPersistentStore() -> WKWebsiteDataStore {
    if let privateDataStore { return privateDataStore }
    let store = WKWebsiteDataStore.nonPersistent()
    privateDataStore = store
    return store
  }

  func resetConfigurations() {
    defaultConfiguration = makeConfiguration(isPrivate: false)
    privateConfiguration = makeConfiguration(isPrivate: true)
  }

  func resetPrivateStorage() {
    privateDataStore = nil
    privateConfiguration = makeConfiguration(isPrivate: true)
  }

  private func makeConfiguration(isPrivate: Bool) -> WKWebViewConfiguration {
    assert(!FeatureList.kUseProfileWebViewConfiguration.enabled)
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = isPrivate ? nonPersistentStore() : websiteDataStore
    configuration.userContentController = WKUserContentController()
    configuration.prepareBraveConfiguration()
    return configuration
  }
}
