// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreData
import Foundation
import XCTest

@testable import Data

final class ProfileDataIsolationTests: XCTestCase {
  func testQueuedWriteRemainsBoundToItsOriginalStore() {
    let original = DataController.shared
    let first = InMemoryDataController()
    let second = InMemoryDataController()
    let releaseFirstOperation = DispatchSemaphore(value: 0)
    defer {
      releaseFirstOperation.signal()
      DataController.shared = original
    }

    DataController.shared = first
    let firstStore = DataController.swiftUIContext.persistentStoreCoordinator
    let firstOperationStarted = expectation(description: "first store queue is blocked")
    let queuedOperationRan = expectation(description: "queued work used first store")

    DataController.perform(save: false) { _ in
      firstOperationStarted.fulfill()
      _ = releaseFirstOperation.wait(timeout: .now() + 10)
    }
    wait(for: [firstOperationStarted], timeout: 5)

    DataController.perform(save: false) { context in
      XCTAssertTrue(context.persistentStoreCoordinator === firstStore)
      queuedOperationRan.fulfill()
    }
    DataController.shared = second
    releaseFirstOperation.signal()
    wait(for: [queuedOperationRan], timeout: 5)
  }

  @MainActor
  func testFlushWaitsForPreviouslyQueuedWork() async {
    let original = DataController.shared
    let controller = InMemoryDataController()
    defer { DataController.shared = original }
    DataController.shared = controller
    let workCompleted = expectation(description: "queued work completed")
    DataController.perform(save: false) { _ in
      workCompleted.fulfill()
    }
    await controller.flushPendingWrites()
    await fulfillment(of: [workCompleted], timeout: 0)
  }
}
