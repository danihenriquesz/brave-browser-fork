// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Security
import Shared

private final class MemoryKeychain: KeychainType {
  private var passwords: [String: String] = [:]

  func storePasswordInKeychain(key: String, password: String) -> OSStatus {
    guard passwords[key] == nil else { return errSecDuplicateItem }
    passwords[key] = password
    return errSecSuccess
  }

  func resetPasswordInKeychain(key: String) -> Bool {
    passwords.removeValue(forKey: key) != nil
  }

  func isPasswordStoredInKeychain(key: String) -> Bool { passwords[key] != nil }
  func getPasswordFromKeychain(key: String) -> String? { passwords[key] }
}

@main
struct MacWalletProfileTests {
  static func main() throws {
    var catalog = MobileProfiles(personal: "Personal")
    let firstProfile = try catalog.add("First")
    let secondProfile = try catalog.add("Second")
    let keychain = MemoryKeychain()
    let first = WalletKeyringFixture(keychain: keychain, mobileProfile: firstProfile)
    let second = WalletKeyringFixture(keychain: keychain, mobileProfile: secondProfile)

    precondition(first.storePasswordInKeychain("first") == errSecSuccess)
    precondition(second.storePasswordInKeychain("second") == errSecSuccess)
    precondition(first.storePasswordInKeychain("updated") == errSecSuccess)
    precondition(first.retrievePasswordFromKeychain() == "updated")
    precondition(second.retrievePasswordFromKeychain() == "second")
    precondition(first.resetKeychainStoredPassword())
    precondition(!first.isKeychainPasswordStored && second.isKeychainPasswordStored)
    precondition(second.retrievePasswordFromKeychain() == "second")
    print("Wallet keychain operations remain bound to their originating profiles")
  }
}
