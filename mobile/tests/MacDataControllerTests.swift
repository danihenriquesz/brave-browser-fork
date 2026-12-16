// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreData
import Foundation

private final class ResultBox: @unchecked Sendable {
  private let lock = NSLock()
  private var result = false
  func set(_ value: Bool) { lock.lock(); result = value; lock.unlock() }
  func get() -> Bool { lock.lock(); defer { lock.unlock() }; return result }
}

@main
struct MacDataControllerTests {
  static func main() async {
    let first = InMemoryDataController()
    let second = InMemoryDataController()
    DataController.shared = first
    let firstStore = DataController.swiftUIContext.persistentStoreCoordinator
    let started = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let done = DispatchSemaphore(value: 0)
    let result = ResultBox()

    DataController.perform(save: false) { _ in
      started.signal()
      precondition(release.wait(timeout: .now() + 15) == .success)
    }
    precondition(started.wait(timeout: .now() + 15) == .success)
    DataController.perform(save: false) { context in
      result.set(context.persistentStoreCoordinator === firstStore)
      done.signal()
    }
    DataController.shared = second
    release.signal()
    precondition(done.wait(timeout: .now() + 15) == .success)
    precondition(result.get(), "Queued work escaped its original profile store")

    DataController.shared = first
    let flushed = ResultBox()
    DataController.perform(save: false) { _ in flushed.set(true) }
    await first.flushPendingWrites()
    precondition(flushed.get(), "The queue barrier returned before earlier work")
    print("Queued profile data operations stay bound to the original store")
  }
}
