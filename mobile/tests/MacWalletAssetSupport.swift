// Minimal wallet types for exercising the production Core Data models on macOS.
import Foundation

public enum BraveWallet {
  public enum CoinType: Int { case eth, sol, ada, fil, btc, zec, dot }
  public enum SPLTokenProgram: Int { case unknown = 0 }
  public enum ZCashTokenType { case none }
  public struct NetworkInfo { public var chainId: String }
  public struct AccountId { public var uniqueKey: String }
  public struct AccountInfo { public var address: String; public var accountId: AccountId }

  public struct BlockchainToken {
    public var contractAddress: String
    public var name: String
    public var logo: String
    public var isCompressed: Bool
    public var isErc20: Bool
    public var isErc721: Bool
    public var isErc1155: Bool
    public var splTokenProgram: SPLTokenProgram
    public var isNft: Bool
    public var isSpam: Bool
    public var symbol: String
    public var decimals: Int32
    public var visible: Bool
    public var tokenId: String
    public var coingeckoId: String
    public var chainId: String
    public var coin: CoinType
    public var zcashTokenType: ZCashTokenType
  }
}
