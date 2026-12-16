// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

private enum TestFailure: Error { case requested, rollback }

@MainActor
private final class TestSwitchBackend: ProfileSwitchBackend {
  typealias PreparedProfile = MobileProfile
  typealias Checkpoint = UUID?
  var events = [String]()
  var failingStep: String?
  var rollbackFails = false
  var blockedStep: String?
  var continuation: CheckedContinuation<Void, Never>?
  var visibleProfile: UUID?
  var persistedProfile: UUID?

  private func step(_ name: String) async throws {
    events.append(name)
    if failingStep == name { throw TestFailure.requested }
    if blockedStep == name {
      await withCheckedContinuation { continuation = $0 }
    }
  }

  func prepare(_ profile: MobileProfile) async throws -> MobileProfile {
    try await step("prepare")
    return profile
  }
  func checkpoint(_ profile: MobileProfile) async throws -> UUID? {
    try await step("checkpoint")
    return profile.id
  }
  func suspend(_ profile: MobileProfile) async throws { try await step("suspend") }
  func activate(_ profile: MobileProfile, prepared: MobileProfile) async throws {
    try await step("activate")
    visibleProfile = profile.id
  }
  func persistSelection(_ profile: MobileProfile) throws {
    events.append("persist")
    if failingStep == "persist" { throw TestFailure.requested }
    persistedProfile = profile.id
  }
  func rollback(to profile: MobileProfile, checkpoint: UUID?) async throws {
    events.append("rollback")
    try Task.checkCancellation()
    if rollbackFails { throw TestFailure.rollback }
    precondition(profile.id == checkpoint)
    visibleProfile = profile.id
  }
}

@main
struct ProfileSwitchCoordinatorTests {
  @MainActor
  static func main() async throws {
    var catalog = MobileProfiles(personal: "Personal")
    let personal = catalog.selection
    let work = try catalog.add("Work")
    let other = try catalog.add("Other")

    let success = TestSwitchBackend()
    let coordinator = ProfileSwitchCoordinator(activeProfile: personal, backend: success)
    try await coordinator.switchProfile(to: work)
    precondition(success.events == ["prepare", "checkpoint", "suspend", "activate", "persist"])
    precondition(coordinator.activeProfile.id == work.id && success.persistedProfile == work.id)
    precondition(!coordinator.isSwitching && !coordinator.needsRecovery)
    try await coordinator.switchProfile(to: work)
    precondition(success.events.count == 5)

    for stage in ["prepare", "checkpoint", "suspend", "activate", "persist"] {
      let backend = TestSwitchBackend()
      backend.failingStep = stage
      let subject = ProfileSwitchCoordinator(activeProfile: personal, backend: backend)
      do {
        try await subject.switchProfile(to: work)
        preconditionFailure("A failed step unexpectedly succeeded")
      } catch {
        precondition(subject.activeProfile.id == personal.id && !subject.isSwitching)
        precondition(!subject.needsRecovery)
        let needsRollback = !["prepare", "checkpoint"].contains(stage)
        precondition(backend.events.contains("rollback") == needsRollback)
        precondition(backend.persistedProfile == nil)
      }
    }

    let broken = TestSwitchBackend()
    broken.failingStep = "activate"
    broken.rollbackFails = true
    let brokenCoordinator = ProfileSwitchCoordinator(activeProfile: personal, backend: broken)
    do {
      try await brokenCoordinator.switchProfile(to: work)
      preconditionFailure("Rollback failure was ignored")
    } catch ProfileSwitchCoordinator<TestSwitchBackend>.Failure.switching(_, let rollback) {
      precondition(rollback != nil && brokenCoordinator.needsRecovery)
    }
    do {
      try await brokenCoordinator.switchProfile(to: other)
      preconditionFailure("Switching continued after rollback failure")
    } catch ProfileSwitchCoordinator<TestSwitchBackend>.Failure.recoveryRequired {}

    let blocked = TestSwitchBackend()
    blocked.blockedStep = "activate"
    let busyCoordinator = ProfileSwitchCoordinator(activeProfile: personal, backend: blocked)
    let pending = Task { try await busyCoordinator.switchProfile(to: work) }
    while blocked.continuation == nil { await Task.yield() }
    do {
      try await busyCoordinator.switchProfile(to: other)
      preconditionFailure("Concurrent switching was accepted")
    } catch ProfileSwitchCoordinator<TestSwitchBackend>.Failure.busy {}
    pending.cancel()
    blocked.continuation?.resume()
    do {
      try await pending.value
      preconditionFailure("Cancellation was ignored")
    } catch {
      precondition(blocked.events.last == "rollback")
      precondition(busyCoordinator.activeProfile.id == personal.id)
      precondition(!busyCoordinator.needsRecovery && !busyCoordinator.isSwitching)
    }
    print("Profile switching rolls back safely on failures and cancellation")
  }
}
