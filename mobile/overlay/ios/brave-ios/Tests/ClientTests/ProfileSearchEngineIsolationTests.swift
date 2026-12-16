// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Shared
import UIKit
import XCTest

@testable import Brave

final class ProfileSearchEngineIsolationTests: XCTestCase {
  @MainActor
  func testCustomEnginesRemainBoundToTheirProfile() async throws {
    var catalog = MobileProfiles(personal: "Personal")
    let firstProfile = try catalog.add("First")
    let secondProfile = try catalog.add("Second")
    defer {
      for url in [firstProfile.searchEnginesURL, secondProfile.searchEnginesURL].compactMap({ $0 }) {
        try? FileManager.default.removeItem(at: url)
      }
      for suite in [firstProfile.defaultsSuite, secondProfile.defaultsSuite].compactMap({ $0 }) {
        UserDefaults.standard.removePersistentDomain(forName: suite)
      }
    }

    func engine(_ name: String) -> OpenSearchEngine {
      OpenSearchEngine(
        engineID: name,
        shortName: name,
        image: UIImage(),
        searchTemplate: "https://\(name.lowercased()).example/?q={searchTerms}",
        suggestTemplate: nil,
        isCustomEngine: true
      )
    }

    let first = LegacyBrowserProfile(mobileProfile: firstProfile).searchEngines
    let second = LegacyBrowserProfile(mobileProfile: secondProfile).searchEngines
    first.shouldShowSearchSuggestions = true
    second.shouldShowSearchSuggestions = false
    XCTAssertTrue(first.shouldShowSearchSuggestions)
    XCTAssertFalse(second.shouldShowSearchSuggestions)
    await first.loadSearchEngines()
    await second.loadSearchEngines()
    try await first.addSearchEngine(engine("FirstProfileSearch"))
    try await second.addSearchEngine(engine("SecondProfileSearch"))

    let restoredFirst = LegacyBrowserProfile(mobileProfile: firstProfile).searchEngines
    let restoredSecond = LegacyBrowserProfile(mobileProfile: secondProfile).searchEngines
    await restoredFirst.loadSearchEngines()
    await restoredSecond.loadSearchEngines()

    let firstNames = Set(restoredFirst.orderedEngines.map(\.shortName))
    let secondNames = Set(restoredSecond.orderedEngines.map(\.shortName))
    XCTAssertTrue(firstNames.contains("FirstProfileSearch"))
    XCTAssertFalse(firstNames.contains("SecondProfileSearch"))
    XCTAssertTrue(secondNames.contains("SecondProfileSearch"))
    XCTAssertFalse(secondNames.contains("FirstProfileSearch"))
  }
}
