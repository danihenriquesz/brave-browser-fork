// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

@main
struct TabManagerRegistryTests {
  static func main() {
    let firstProfile = ProfileWebKitState()
    let secondProfile = ProfileWebKitState()
    let visible = TabManager(firstProfile, privateTabs: 0)
    var suspended: TabManager? = TabManager(firstProfile, privateTabs: 2)
    let otherProfile = TabManager(secondProfile, privateTabs: 1)

    precondition(TabManager.hasTabs(firstProfile, excluding: visible))
    precondition(!TabManager.hasTabs(secondProfile, excluding: otherProfile))
    suspended?.privateTabCount = 0
    precondition(!TabManager.hasTabs(firstProfile, excluding: visible))
    suspended?.privateTabCount = 2
    precondition(TabManager.hasTabs(firstProfile, excluding: visible))
    suspended = nil
    precondition(!TabManager.hasTabs(firstProfile, excluding: visible))
    withExtendedLifetime((visible, otherProfile)) {}
    print("Suspended private tabs protect only their own profile's store")
  }
}
