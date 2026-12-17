// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import BraveCore
import class BraveWallet.Keychain
import Foundation
import Observation
import Shared
import SwiftUI

private func profileText(_ key: String) -> String {
  NSLocalizedString(key, tableName: "MobileProfiles", bundle: .module, comment: "")
}

// All iPad windows edit the same catalogue and share one switch in progress.
@Observable @MainActor
private final class ProfileEditor {
  static let shared = ProfileEditor()
  private(set) var value = try? BrowserProfileSession.read()
  private(set) var isSwitching = false
  var runningID: UUID? { BrowserProfileSession.current.id }

  func select(_ profile: MobileProfile, using switchProfile: ProfileSwitchAction) async throws {
    guard !isSwitching else { throw MobileProfiles.Failure.invalidProfile }
    isSwitching = true
    defer { isSwitching = false }
    try await switchProfile(profile)
    value = try BrowserProfileSession.read()
  }

  func update(_ change: (inout MobileProfiles) throws -> Void) throws {
    guard var copy = value else { throw MobileProfiles.Failure.invalidProfile }
    try change(&copy)
    try BrowserProfileSession.save(copy)
    value = copy
  }

  func remove(_ profile: MobileProfile) throws {
    guard let id = profile.id, let suite = profile.defaultsSuite, let previous = value
    else { throw MobileProfiles.Failure.protectedProfile }
    try update { try $0.remove(id, runningID: runningID) }
    guard BraveCoreMain.removeMobileProfile(id) else {
      try update { $0 = previous }
      throw MobileProfiles.Failure.protectedProfile
    }
    Keychain().resetPasswordInKeychain(key: profile.walletPasswordKey)
    UserDefaults.standard.removePersistentDomain(forName: suite)
    let directory = BrowserProfileSession.catalogueURL.deletingLastPathComponent()
    let database = directory.appendingPathComponent(profile.databaseName)
    var files = ["", "-shm", "-wal", "-journal"].map { URL(fileURLWithPath: database.path + $0) }
    if let url = profile.searchEnginesURL { files.append(url) }
    for file in files where FileManager.default.fileExists(atPath: file.path) {
      try FileManager.default.removeItem(at: file)
    }
  }
}

@MainActor
struct MobileProfilesView: View {
  static var title: String { profileText("title") }
  let switchProfile: ProfileSwitchAction

  @State private var editor = ProfileEditor.shared
  @State private var draft = ""
  @State private var editing: MobileProfile?
  @State private var removing: MobileProfile?
  @State private var prompt = false
  @State private var confirmRemoval = false
  @State private var errorText: String?

  init(switchProfile: @escaping ProfileSwitchAction) {
    self.switchProfile = switchProfile
  }

  var body: some View {
    List {
      if let catalog = editor.value {
        Section {
          ForEach(catalog.profiles) { profile in
            HStack {
              Button {
                select(profile)
              } label: {
                HStack {
                  Text(verbatim: profile.name)
                    .foregroundStyle(.primary)
                  Spacer()
                  if profile.id == editor.runningID {
                    Text(profileText("active")).foregroundStyle(.secondary)
                  }
                }
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .accessibilityAddTraits(profile.id == catalog.selectedID ? .isSelected : [])
              Menu {
                Button(profileText("rename")) { edit(profile) }
                if profile.id != nil && profile.id != editor.runningID && profile.id != catalog.selectedID {
                  Button(profileText("delete"), role: .destructive) {
                    removing = profile
                    confirmRemoval = true
                  }
                }
              } label: {
                Image(systemName: "ellipsis.circle")
                  .frame(minWidth: 44, minHeight: 44)
              }
              .accessibilityLabel(profileText("actions") + " " + profile.name)
            }
          }
          Button(profileText("add")) { edit(nil) }
        } footer: {
          Text(profileText("explanation"))
        }
      } else {
        Text(profileText("failed"))
      }
    }
    .disabled(editor.isSwitching)
    .navigationTitle(Self.title)
    .alert(profileText(editing == nil ? "add" : "rename"), isPresented: $prompt) {
      TextField(profileText("name"), text: $draft)
      Button(profileText("save")) {
        var created: MobileProfile?
        perform {
          try editor.update { catalog in
            if let editing {
              try catalog.rename(editing.id, to: draft)
            } else {
              created = try catalog.add(draft)
            }
          }
        }
        if let created { select(created) }
      }
      Button(profileText("cancel"), role: .cancel) {}
    }
    .alert(profileText("delete"), isPresented: $confirmRemoval, presenting: removing) { profile in
      Button(profileText("delete"), role: .destructive) {
        perform { try editor.remove(profile) }
      }
      Button(profileText("cancel"), role: .cancel) {}
    } message: { profile in
      Text(verbatim: String(format: profileText("warning"), profile.name))
    }
    .alert(
      Self.title,
      isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(errorText ?? "")
    }
  }

  private func edit(_ profile: MobileProfile?) {
    editing = profile
    draft = profile?.name ?? ""
    prompt = true
  }

  private func select(_ profile: MobileProfile) {
    Task { @MainActor in
      do {
        try await editor.select(profile, using: switchProfile)
      } catch {
        errorText = profileText("failed")
      }
    }
  }

  private func perform(_ action: () throws -> Void) {
    do {
      try action()
    } catch MobileProfiles.Failure.invalidName {
      errorText = profileText("invalid")
    } catch MobileProfiles.Failure.duplicateName {
      errorText = profileText("duplicate")
    } catch {
      errorText = profileText("failed")
    }
  }
}
