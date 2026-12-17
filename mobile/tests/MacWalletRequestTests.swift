import Foundation
import Shared

@main struct MacWalletRequestTests {
  @MainActor static func main() throws {
    var catalog = MobileProfiles(personal: "Personal")
    let first = catalog.selection
    let second = try catalog.add("Work")
    let previous = BrowserProfileSession.current
    defer { BrowserProfileSession.setCurrent(previous) }
    BrowserProfileSession.setCurrent(first)
    let firstStore = DataController(name: "first")
    let secondStore = DataController(name: "second")
    let origin = URLOrigin(url: URL(string: "https://example.com")!)
    let firstManager = WalletProviderPermissionRequestsManager.forProfile(first)
    let secondManager = WalletProviderPermissionRequestsManager.forProfile(second)
    precondition(firstManager !== secondManager)
    let firstRequest = firstManager.beginRequest(
      for: origin, accounts: ["A"], coinType: .eth,
      providerHandler: nil, controller: firstStore
    )
    _ = secondManager.beginRequest(
      for: origin, accounts: ["B"], coinType: .eth,
      providerHandler: nil, controller: secondStore
    )
    BrowserProfileSession.setCurrent(second)
    firstRequest.decisionHandler(.granted(accounts: ["A"]))
    precondition(Domain.writes.count == 1 && Domain.writes[0].0 == "first")
    precondition(!firstManager.hasPendingRequest(for: origin, coinTypes: [.eth]))
    precondition(secondManager.hasPendingRequest(for: origin, coinTypes: [.eth]))

    let firstAccounts = WalletProviderAccountCreationRequestManager.forProfile(first)
    let secondAccounts = WalletProviderAccountCreationRequestManager.forProfile(second)
    firstAccounts.beginRequest(for: origin, coinType: .sol)
    secondAccounts.beginRequest(for: origin, coinType: .sol)
    firstAccounts.cancelAllPendingRequests(coins: [.sol])
    precondition(!firstAccounts.hasPendingRequest(for: origin, coinType: .sol))
    precondition(secondAccounts.hasPendingRequest(for: origin, coinType: .sol))
    print("Wallet requests and decisions remain attached to their profile")
  }
}
