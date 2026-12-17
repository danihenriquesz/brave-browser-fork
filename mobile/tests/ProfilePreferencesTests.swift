// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Shared

enum ProfileMode: String {
  case normal
  case compact
}

private final class BindingObserver: NSObject, PreferencesObserver {
  let onChange: () -> Void
  init(onChange: @escaping () -> Void) { self.onChange = onChange }
  func preferencesDidChange(for key: String) { onChange() }
}

@main
struct ProfilePreferencesTests {
  static func main() throws {
    var profiles = MobileProfiles(personal: "Personal")
    let personal = profiles.selection
    let work = try profiles.add("Work")
    let key = "profile-test-" + UUID().uuidString
    let originallyRunning = BrowserProfileSession.current
    defer { BrowserProfileSession.setCurrent(originallyRunning) }

    BrowserProfileSession.setCurrent(personal)
    try Preferences.activateProfile(personal)
    let theme = Preferences.Option<String>(key: key, default: "default")
    let optional = Preferences.Option<String?>(key: key + "-optional", default: nil)
    let mode = Preferences.Option<ProfileMode>(key: key + "-mode", default: .normal)
    let transition = Preferences.Option<String>(key: key + "-transition", default: "unset")
    let lock = Preferences.Option<Bool>(
      key: key + "-lock", default: false, container: Preferences.applicationContainer
    )
    theme.value = "personal"
    optional.value = "personal value"
    mode.value = .compact
    lock.value = true

    var personalNotifications = 0
    let personalObserver = BindingObserver { personalNotifications += 1 }
    theme.observe(from: personalObserver)
    var applicationNotifications = 0
    let applicationObserver = BindingObserver { applicationNotifications += 1 }
    lock.observe(from: applicationObserver)

    BrowserProfileSession.setCurrent(work)
    try transition.write("prepared for work", for: work)
    precondition(transition.value == "unset")
    var checkedReentry = false
    let observer = BindingObserver {
      let current = Preferences.defaultContainer
      precondition(theme.container === current)
      precondition(optional.container === current)
      precondition(mode.container === current)
      if !checkedReentry {
        checkedReentry = true
        do {
          try Preferences.activateProfile(work)
          preconditionFailure("A nested activation was accepted")
        } catch Preferences.ProfileBindingError.activationInProgress {
          // A second transition must wait until the first one finishes.
        } catch {
          preconditionFailure("Unexpected activation error")
        }
      }
    }
    theme.observe(from: observer)
    optional.observe(from: observer)
    mode.observe(from: observer)

    try Preferences.activateProfile(work)
    precondition(checkedReentry)
    precondition(personalNotifications == 0)
    precondition(theme.value == "default")
    precondition(optional.value == nil)
    precondition(mode.value == .normal)
    precondition(transition.value == "prepared for work")
    precondition(lock.value)
    precondition(Preferences.defaultContainer.object(forKey: key) == nil)
    try lock.write(false, for: personal)
    precondition(applicationNotifications == 1)
    lock.value = true

    theme.value = "work"
    optional.value = "work value"
    let workDefaults = UserDefaults(suiteName: work.defaultsSuite!)!
    precondition(theme.read(in: Preferences.applicationContainer) == "personal")
    precondition(theme.read(in: workDefaults) == "work")
    precondition(theme.read(in: nil) == "default")
    try theme.write("personal updated", for: personal)
    precondition(theme.value == "work")
    let personalValue = try theme.read(for: personal)
    let workValue = try theme.read(for: work)
    precondition(personalValue == "personal updated")
    precondition(workValue == "work")
    precondition(personalNotifications == 0)
    BrowserProfileSession.setCurrent(personal)
    try Preferences.activateProfile(personal)
    precondition(personalNotifications > 0)
    precondition(theme.value == "personal updated")
    precondition(optional.value == "personal value")
    precondition(mode.value == .compact)
    precondition(lock.value)

    BrowserProfileSession.setCurrent(work)
    try Preferences.activateProfile(work)
    precondition(theme.value == "work")
    precondition(optional.value == "work value")
    withExtendedLifetime((observer, personalObserver, applicationObserver)) {}
    print("Profile preferences remain separate after switching")
  }
}
