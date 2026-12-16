// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Shared

extension Preferences {
  enum Search {
    static let quickSearchOrder = Option<[String]?>(key: "test.quick-order", default: nil)
    static let quickSearchDisabled = Option<[String]?>(key: "test.quick-disabled", default: nil)
    static let defaultEngineName = Option<String?>(key: "test.default-engine", default: nil)
  }
}

struct QuickSearchItemID: Equatable {
  let rawValue: String
}

@main
struct MacQuickSearchProfileTests {
  static func main() throws {
    var catalog = MobileProfiles(personal: "Personal")
    let first = try catalog.add("First")
    let second = try catalog.add("Second")
    BrowserProfileSession.setCurrent(first)
    try Preferences.activateProfile(first)
    try Preferences.Search.quickSearchOrder.write(["beta", "alpha"], for: first)
    BrowserProfileSession.setCurrent(second)
    try Preferences.activateProfile(second)
    try Preferences.Search.quickSearchOrder.write(["second"], for: second)

    let alpha = QuickSearchItemID(rawValue: "alpha")
    alpha.moveToFrontOfQuickSearchOrder(profile: first)
    alpha.setQuickSearchEnabled(false, profile: first)
    let firstOrder = try Preferences.Search.quickSearchOrder.read(for: first)
    let secondOrder = try Preferences.Search.quickSearchOrder.read(for: second)
    precondition(firstOrder == ["alpha", "beta"] && secondOrder == ["second"])
    precondition(!alpha.isQuickSearchEnabled(for: first))
    precondition(alpha.isQuickSearchEnabled(for: second))

    let renamed = QuickSearchItemID(rawValue: "renamed")
    alpha.rekeyQuickSearchState(to: renamed, profile: first)
    let renamedOrder = try Preferences.Search.quickSearchOrder.read(for: first)
    precondition(renamedOrder == ["renamed", "beta"])
    precondition(!renamed.isQuickSearchEnabled(for: first))
    renamed.removeQuickSearchState(profile: first)
    let cleanedOrder = try Preferences.Search.quickSearchOrder.read(for: first)
    precondition(cleanedOrder == ["beta"] && renamed.isQuickSearchEnabled(for: first))

    let firstSearch = SearchPreferenceFixture(profile: first)
    let secondSearch = SearchPreferenceFixture(profile: second)
    firstSearch.setName("First engine")
    secondSearch.setName("Second engine")
    precondition(firstSearch.name() == "First engine")
    precondition(secondSearch.name() == "Second engine")
    print("Quick-search changes remain attached to their originating profile")
  }
}
