// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Shared
import WebKit

@main
struct MacProfileWebKitTests {
  @MainActor static func main() throws {
    var catalog = MobileProfiles(personal: "Personal")
    let firstProfile = try catalog.add("First")
    let secondProfile = try catalog.add("Second")
    let first = ProfileWebKitState.shared(for: firstProfile)
    let sameFirst = ProfileWebKitState.shared(for: firstProfile)
    let second = ProfileWebKitState.shared(for: secondProfile)
    precondition(first === sameFirst && first !== second)
    precondition(first.websiteDataStore.identifier == firstProfile.id)
    precondition(second.websiteDataStore.identifier == secondProfile.id)
    precondition(first.websiteDataStore.isPersistent && second.websiteDataStore.isPersistent)

    let firstPrivate = first.nonPersistentStore()
    let secondPrivate = second.nonPersistentStore()
    precondition(firstPrivate === sameFirst.nonPersistentStore())
    precondition(firstPrivate !== secondPrivate)
    precondition(!firstPrivate.isPersistent && !secondPrivate.isPersistent)
    precondition(first.privateConfiguration.websiteDataStore === firstPrivate)
    precondition(second.privateConfiguration.websiteDataStore === secondPrivate)

    first.resetPrivateStorage()
    precondition(first.nonPersistentStore() !== firstPrivate)
    precondition(second.nonPersistentStore() === secondPrivate)
    print("WebKit profile stores and private stores remain isolated")
  }
}
