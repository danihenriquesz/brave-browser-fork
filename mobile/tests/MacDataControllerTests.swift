// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreData
import Foundation
import Shared

@objc(ProfileTestRecord)
final class ProfileTestRecord: NSManagedObject, CRUD {
  @NSManaged var value: String
}

func makeProfileTestModel() -> NSManagedObjectModel {
  let attribute = NSAttributeDescription()
  attribute.name = "value"
  attribute.attributeType = .stringAttributeType
  attribute.isOptional = false
  let entity = NSEntityDescription()
  entity.name = "ProfileTestRecord"
  entity.managedObjectClassName = NSStringFromClass(ProfileTestRecord.self)
  entity.properties = [attribute]
  let model = NSManagedObjectModel(
    contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])
  )!
  model.entities.append(entity)
  return model
}

private final class SQLiteTestController: DataController {
  private let url: URL

  init(url: URL, prepareImmediately: Bool = true) {
    self.url = url
    super.init()
    if prepareImmediately { initializeOnce() }
  }

  override func addPersistentStore(for container: NSPersistentContainer, store: URL) {
    container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
  }
}

private final class ResultBox: @unchecked Sendable {
  private let lock = NSLock()
  private var result = false
  func set(_ value: Bool) { lock.lock(); result = value; lock.unlock() }
  func get() -> Bool { lock.lock(); defer { lock.unlock() }; return result }
}

@main
struct MacDataControllerTests {
  @MainActor
  static func main() async {
    let first = InMemoryDataController()
    let second = InMemoryDataController()
    DataController.shared = first
    let firstViewContext = DataController.swiftUIContext
    let firstStore = firstViewContext.persistentStoreCoordinator
    let started = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let done = DispatchSemaphore(value: 0)
    let result = ResultBox()
    let ownerResult = ResultBox()

    DataController.perform(save: false) { _ in
      started.signal()
      precondition(release.wait(timeout: .now() + 15) == .success)
    }
    precondition(started.wait(timeout: .now() + 15) == .success)
    DataController.perform(save: false) { context in
      result.set(context.persistentStoreCoordinator === firstStore)
      ownerResult.set(DataController.owningViewContext(for: context) === firstViewContext)
      done.signal()
    }
    DataController.shared = second
    release.signal()
    precondition(done.wait(timeout: .now() + 15) == .success)
    precondition(result.get(), "Queued work escaped its original profile store")
    precondition(ownerResult.get(), "Queued work lost its original view context")

    let explicitResult = ResultBox()
    first.perform(save: false) { context in
      explicitResult.set(context.persistentStoreCoordinator === firstStore)
    }
    await first.flushPendingWrites()
    precondition(explicitResult.get(), "Explicit work used the globally selected store")

    DataController.shared = first
    let flushed = ResultBox()
    DataController.perform(save: false) { _ in flushed.set(true) }
    await first.flushPendingWrites()
    precondition(flushed.get(), "The queue barrier returned before earlier work")

    let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let profileA = SQLiteTestController(url: directory.appendingPathComponent("profile-a.sqlite"))
    let profileB = SQLiteTestController(url: directory.appendingPathComponent("profile-b.sqlite"))
    for (controller, value) in [(profileA, "A"), (profileB, "B")] {
      controller.perform { context in
        let record = NSEntityDescription.insertNewObject(
          forEntityName: "ProfileTestRecord", into: context
        ) as! ProfileTestRecord
        record.value = value
      }
      await controller.flushPendingWrites()
    }

    DataController.shared = profileA
    let viewA = DataController.swiftUIContext
    let recordA = viewA.performAndWait {
      try! viewA.fetch(NSFetchRequest<ProfileTestRecord>(entityName: "ProfileTestRecord")).first!
    }
    DataController.shared = profileB
    let viewB = DataController.swiftUIContext
    let recordB = viewB.performAndWait {
      try! viewB.fetch(NSFetchRequest<ProfileTestRecord>(entityName: "ProfileTestRecord")).first!
    }

    let prepared = SQLiteTestController(
      url: directory.appendingPathComponent("prepared.sqlite"), prepareImmediately: false
    )
    async let firstPreparation: Void = prepared.prepareForProfileSwitch()
    async let secondPreparation: Void = prepared.prepareForProfileSwitch()
    try! await firstPreparation
    try! await secondPreparation
    precondition(DataController.shared === profileB)
    precondition(prepared.boundViewContext.persistentStoreCoordinator?.persistentStores.count == 1)

    let blocker = directory.appendingPathComponent("not-a-directory")
    try! Data().write(to: blocker)
    let failed = SQLiteTestController(
      url: blocker.appendingPathComponent("unavailable.sqlite"), prepareImmediately: false
    )
    do {
      try await failed.prepareForProfileSwitch()
      preconditionFailure("An inaccessible profile store was accepted")
    } catch {
      precondition(DataController.shared === profileB, "Failed preparation changed the active profile")
      precondition(recordB.value == "B", "Failed preparation damaged the active profile")
    }

    DataController.shared = profileA
    let deleteStarted = DispatchSemaphore(value: 0)
    let allowDelete = DispatchSemaphore(value: 0)
    DataController.perform(save: false) { _ in
      deleteStarted.signal()
      precondition(allowDelete.wait(timeout: .now() + 15) == .success)
    }
    precondition(deleteStarted.wait(timeout: .now() + 15) == .success)
    ProfileTestRecord.deleteAll()
    DataController.shared = profileB
    allowDelete.signal()
    await profileA.flushPendingWrites()
    viewA.performAndWait {
      precondition(recordA.isDeleted, "A batch deletion was not merged into its owning profile")
    }
    viewB.performAndWait {
      precondition(!recordB.isDeleted && recordB.value == "B", "A batch deletion affected another profile")
    }

    var profiles = MobileProfiles(personal: "Personal")
    let profileAID = try! profiles.add("First")
    let profileBID = try! profiles.add("Second")
    let sessionA = InMemoryDataController(profile: profileAID)
    let sessionB = InMemoryDataController(profile: profileBID)
    let windowID = UUID()
    let tabID = UUID()
    for (controller, title) in [(sessionA, "A"), (sessionB, "B")] {
      DataController.shared = controller
      SessionWindow.createWindow(isSelected: true, uuid: windowID)
      SessionTab.createIfNeeded(
        windowId: windowID, tabId: tabID, title: title,
        tabURL: URL(string: "https://example.com")!, isPrivate: false,
        controller: controller
      )
      await controller.flushPendingWrites()
    }
    DataController.shared = sessionB
    SessionTab.update(
      tabId: tabID, interactionState: Data([7, 8]), title: "Changed A",
      url: URL(string: "https://a.example")!, controller: sessionA
    )
    let groupID = UUID()
    SessionTabGroup.create(
      groupId: groupID, windowId: windowID, title: "A group", tabIds: [tabID],
      controller: sessionA
    )
    await sessionA.flushPendingWrites()
    let tabA = SessionTab.from(tabId: tabID, controller: sessionA)!
    let tabB = SessionTab.from(tabId: tabID, controller: sessionB)!
    precondition(tabA.title == "Changed A" && tabA.interactionState == Data([7, 8]))
    precondition(tabB.title == "B" && tabB.interactionState.isEmpty)
    precondition(SessionTabGroup.all(windowId: windowID, controller: sessionA).count == 1)
    precondition(SessionTabGroup.all(windowId: windowID, controller: sessionB).isEmpty)

    let url = URL(string: "https://example.com/shared")!
    RecentlyClosed.insert(
      SavedRecentlyClosed(url: url, title: "A", interactionState: nil, order: 0),
      controller: sessionA
    )
    RecentlyClosed.insert(
      SavedRecentlyClosed(url: url, title: "B", interactionState: nil, order: 0),
      controller: sessionB
    )
    await sessionA.flushPendingWrites()
    await sessionB.flushPendingWrites()
    DataController.shared = sessionB
    RecentlyClosed.remove(with: url.absoluteString, controller: sessionA)
    await sessionA.flushPendingWrites()
    precondition(RecentlyClosed.all(controller: sessionA).isEmpty)
    precondition(RecentlyClosed.all(controller: sessionB).first?.title == "B")

    for (controller, host) in [(sessionA, "first.example"), (sessionB, "second.example")] {
      controller.perform { context in
        let domain = NSEntityDescription.insertNewObject(forEntityName: "Domain", into: context) as! Domain
        domain.url = host
      }
      await controller.flushPendingWrites()
    }
    DataController.shared = sessionB
    let firstDomains = Domain.frc(controller: sessionA)
    let secondDomains = Domain.frc(controller: sessionB)
    try! firstDomains.performFetch()
    try! secondDomains.performFetch()
    precondition(firstDomains.fetchedObjects?.compactMap(\.url) == ["first.example"])
    precondition(secondDomains.fetchedObjects?.compactMap(\.url) == ["second.example"])

    let dapp = URL(string: "https://example.com/dapp")!
    Domain.setWalletPermissions(forUrl: dapp, coin: .eth, accounts: ["A"], grant: true, controller: sessionA)
    Domain.setWalletPermissions(forUrl: dapp, coin: .eth, accounts: ["B"], grant: true, controller: sessionB)
    await sessionA.flushPendingWrites()
    await sessionB.flushPendingWrites()
    precondition(Domain.walletPermissions(forUrl: dapp, coin: .eth, controller: sessionA) == ["A"])
    precondition(Domain.walletPermissions(forUrl: dapp, coin: .eth, controller: sessionB) == ["B"])
    Domain.setWalletPermissions(forUrl: dapp, coin: .eth, accounts: ["A"], grant: false, controller: sessionA)
    await sessionA.flushPendingWrites()
    precondition(Domain.walletPermissions(forUrl: dapp, coin: .eth, controller: sessionA) == [])
    precondition(Domain.walletPermissions(forUrl: dapp, coin: .eth, controller: sessionB) == ["B"])

    let token = BraveWallet.BlockchainToken(
      contractAddress: "0x123", name: "Test", logo: "", isCompressed: false,
      isErc20: true, isErc721: false, isErc1155: false, splTokenProgram: .unknown,
      isNft: false, isSpam: false, symbol: "TST", decimals: 18, visible: true,
      tokenId: "", coingeckoId: "", chainId: "test", coin: .eth, zcashTokenType: .none
    )
    DataController.shared = sessionB
    await WalletUserAsset.addUserAsset(token: token, controller: sessionA)
    await WalletUserAsset.addUserAsset(token: token, controller: sessionB)
    await WalletUserAssetBalance.updateBalance(for: token, balance: "100", account: "one", controller: sessionA)
    await WalletUserAssetBalance.updateBalance(for: token, balance: "200", account: "one", controller: sessionB)
    await sessionA.flushPendingWrites()
    await sessionB.flushPendingWrites()
    precondition(WalletUserAsset.getUserAsset(token: token, context: sessionA.profileViewContext) != nil)
    precondition(WalletUserAsset.getUserAsset(token: token, context: sessionB.profileViewContext) != nil)
    precondition(WalletUserAssetBalance.getBalances(context: sessionA.profileViewContext)?.first?.balance == "100")
    precondition(WalletUserAssetBalance.getBalances(context: sessionB.profileViewContext)?.first?.balance == "200")
    await WalletUserAssetBalance.removeBalances(controller: sessionA)
    await WalletUserAssetGroup.removeAllGroup(controller: sessionA)
    await sessionA.flushPendingWrites()
    precondition(WalletUserAssetBalance.getBalances(context: sessionA.profileViewContext)?.isEmpty == true)
    precondition(WalletUserAssetBalance.getBalances(context: sessionB.profileViewContext)?.first?.balance == "200")
    precondition(WalletUserAsset.getUserAsset(token: token, context: sessionB.profileViewContext) != nil)

    for controller in [sessionA, sessionB] {
      controller.perform { context in
        let item = RecentSearch(context: context)
        item.websiteUrl = "https://example.com/search"
        item.dateAdded = Date()
      }
      await controller.flushPendingWrites()
    }
    DataController.shared = sessionB
    RecentSearch.remove(baseDomains: ["example.com"], controller: sessionA)
    await sessionA.flushPendingWrites()
    let request = NSFetchRequest<RecentSearch>(entityName: "RecentSearch")
    precondition(try! sessionA.boundViewContext.count(for: request) == 0)
    precondition(try! sessionB.boundViewContext.count(for: request) == 1)
    sessionA.perform { context in
      let item = RecentSearch(context: context)
      item.websiteUrl = "https://another.example/search"
      item.dateAdded = Date()
    }
    await sessionA.flushPendingWrites()
    RecentSearch.removeAll(controller: sessionA)
    await sessionA.flushPendingWrites()
    precondition(try! sessionA.boundViewContext.count(for: request) == 0)
    precondition(try! sessionB.boundViewContext.count(for: request) == 1)
    RecentSearch.addItem(type: .text, text: "profile A", websiteUrl: nil, controller: sessionA)
    RecentSearch.addItem(type: .text, text: "profile B", websiteUrl: nil, controller: sessionB)
    await sessionA.flushPendingWrites()
    await sessionB.flushPendingWrites()
    precondition(RecentSearch.totalCount(controller: sessionA) == 1)
    precondition(RecentSearch.totalCount(controller: sessionB) == 2)
    precondition(RecentSearch.getItem(text: "profile A", websiteUrl: nil, controller: sessionA) != nil)
    precondition(RecentSearch.getItem(text: "profile A", websiteUrl: nil, controller: sessionB) == nil)
    let recentA = RecentSearch.frc(controller: sessionA)
    try! recentA.performFetch()
    precondition(recentA.fetchedObjects?.count == 1)
    RecentSearch.removeItem(query: "profile A", controller: sessionA)
    await sessionA.flushPendingWrites()
    precondition(RecentSearch.totalCount(controller: sessionA) == 0)
    precondition(RecentSearch.totalCount(controller: sessionB) == 2)
    print("Tab sessions and groups remain attached to their originating profiles")
    print("Queued profile data operations stay bound to the original store")
  }
}
