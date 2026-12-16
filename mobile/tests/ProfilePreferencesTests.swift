// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Shared

enum ProfileMode: String {
  case normal
  case compact
}

@main
struct ProfilePreferencesTests {
  static func main() throws {
    var profiles = MobileProfiles(personal: "Personal")
    let personal = profiles.selection
    let work = try profiles.add("Work")
    let key = "profile-test-" + UUID().uuidString

    try Preferences.activateProfile(personal)
    let theme = Preferences.Option<String>(key: key, default: "default")
    let optional = Preferences.Option<String?>(key: key + "-optional", default: nil)
    let mode = Preferences.Option<ProfileMode>(key: key + "-mode", default: .normal)
    let lock = Preferences.Option<Bool>(
      key: key + "-lock", default: false, container: Preferences.applicationContainer
    )
    theme.value = "personal"
    optional.value = "personal value"
    mode.value = .compact
    lock.value = true

    try Preferences.activateProfile(work)
    precondition(theme.value == "default")
    precondition(optional.value == nil)
    precondition(mode.value == .normal)
    precondition(lock.value)
    precondition(Preferences.defaultContainer.object(forKey: key) == nil)

    theme.value = "work"
    optional.value = "work value"
    try Preferences.activateProfile(personal)
    precondition(theme.value == "personal")
    precondition(optional.value == "personal value")
    precondition(mode.value == .compact)
    precondition(lock.value)

    try Preferences.activateProfile(work)
    precondition(theme.value == "work")
    precondition(optional.value == "work value")
    print("Profile preferences remain separate after switching")
  }
}
