// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

protocol Profile: AnyObject {
  var name: String { get }
  var originalProfile: any Profile { get }
}

private final class FakeProfile: Profile {
  let name: String
  private let original: (any Profile)?
  var originalProfile: any Profile { original ?? self }
  init(name: String, original: (any Profile)? = nil) {
    self.name = name
    self.original = original
  }
}

@main
struct MacUserScriptProfileTests {
  static func main() {
    let firstProfile = FakeProfile(name: "first")
    let firstPrivate = FakeProfile(name: "", original: firstProfile)
    let secondProfile = FakeProfile(name: "second")
    let first = UserScriptManager.forProfile(firstProfile)
    let second = UserScriptManager.forProfile(secondProfile)
    precondition(first === UserScriptManager.forProfile(firstPrivate))
    precondition(first !== second)
    first.isWalletCreated = true
    precondition(!second.isWalletCreated)
    second.isWalletCreated = true
    first.isWalletCreated = false
    precondition(second.isWalletCreated && !first.isWalletCreated)
    print("Injected wallet script state remains attached to its profile")
  }
}
