import Foundation

public enum BraveWallet {
  public enum CoinType: Int, Hashable { case eth, sol, ada }
}
public struct URLOrigin: Equatable {
  public let url: URL?
  public init(url: URL) { self.url = url }
}
public typealias RequestPermissionsCallback = (Int, [String]?) -> Void
public final class DataController {
  public static let shared = DataController(name: "default")
  let name: String
  init(name: String) { self.name = name }
}
public enum Domain {
  static var writes: [(String, [String])] = []
  public static func setWalletPermissions(
    forUrl url: URL, coin: BraveWallet.CoinType, accounts: [String], grant: Bool,
    controller: DataController
  ) {
    writes.append((controller.name, accounts))
  }
}
