// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A browser window requests the shared application lifecycle to switch profiles.
public typealias ProfileSwitchAction = @MainActor (MobileProfile) async throws -> Void

/// The app supplies the profile-specific browser lifecycle to the coordinator.
@MainActor
public protocol ProfileSwitchBackend {
  associatedtype PreparedProfile
  associatedtype Checkpoint

  /// Preparation must not change the active profile or its open windows.
  func prepare(_ profile: MobileProfile) async throws -> PreparedProfile
  /// Captures everything needed to restore the current profile, including private tabs.
  func checkpoint(_ profile: MobileProfile) async throws -> Checkpoint
  /// Stops old-profile work and flushes pending writes. It may fail after partial suspension.
  func suspend(_ profile: MobileProfile) async throws
  func activate(_ profile: MobileProfile, prepared: PreparedProfile) async throws
  /// Persists the chosen profile atomically after the target has activated.
  func persistSelection(_ profile: MobileProfile) throws
  /// Restores the previous profile after any failure during suspension or activation.
  func rollback(to profile: MobileProfile, checkpoint: Checkpoint) async throws
}

@MainActor
public final class ProfileSwitchCoordinator<Backend: ProfileSwitchBackend> {
  public enum Failure: Error {
    case busy
    case recoveryRequired
    case switching(underlying: any Error, rollback: (any Error)?)
  }

  public private(set) var activeProfile: MobileProfile
  public private(set) var isSwitching = false
  public private(set) var needsRecovery = false
  private let backend: Backend

  public init(activeProfile: MobileProfile, backend: Backend) {
    self.activeProfile = activeProfile
    self.backend = backend
  }

  public func switchProfile(to target: MobileProfile) async throws {
    guard !needsRecovery else { throw Failure.recoveryRequired }
    guard !isSwitching else { throw Failure.busy }
    guard target.id != activeProfile.id else { return }
    isSwitching = true
    defer { isSwitching = false }

    try Task.checkCancellation()
    let prepared = try await backend.prepare(target)
    try Task.checkCancellation()
    let previous = activeProfile
    let snapshot = try await backend.checkpoint(previous)
    try Task.checkCancellation()

    do {
      try await backend.suspend(previous)
      try Task.checkCancellation()
      try await backend.activate(target, prepared: prepared)
      try Task.checkCancellation()
      try backend.persistSelection(target)
      activeProfile = target
    } catch {
      let originalError = error
      do {
        let rollback = Task { @MainActor in
          try await self.backend.rollback(to: previous, checkpoint: snapshot)
        }
        try await rollback.value
      } catch {
        needsRecovery = true
        throw Failure.switching(underlying: originalError, rollback: error)
      }
      throw Failure.switching(underlying: originalError, rollback: nil)
    }
  }
}
