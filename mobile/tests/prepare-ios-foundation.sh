#!/bin/bash
set -euo pipefail
workspace="$(cd "$(dirname "$0")/../.." && pwd)"
core="${1:?Pass a fresh directory for the Brave Core checkout}"
mkdir -p "$(dirname "$core")"
git clone --depth 1 --filter=blob:none --no-checkout --branch v1.103.44 \
  https://github.com/brave/brave-core.git "$core"
git -C "$core" sparse-checkout set --no-cone \
  /ios/app/brave_core_main.mm \
  /ios/app/brave_core_main.h \
  /ios/app/brave_core_switches.h \
  /ios/brave-ios/App/iOS/Delegates/SceneDelegate.swift \
  /ios/brave-ios/Sources/Brave/Frontend/Browser/TabManager.swift \
  /ios/brave-ios/Sources/Brave/Frontend/Browser/UserScriptManager.swift \
  /ios/brave-ios/Sources/Brave/Frontend/Browser/Search/QuickSearch/QuickSearchOrder.swift \
  /ios/brave-ios/Sources/Brave/Frontend/Browser/Search/SearchEngines.swift \
  /ios/brave-ios/Sources/Data/models/DataController.swift \
  /ios/brave-ios/Sources/Data/models/InMemoryDataController.swift \
  /ios/brave-ios/Sources/Data/models/CRUDProtocols.swift \
  /ios/brave-ios/Sources/Data/models/SessionTab.swift \
  /ios/brave-ios/Sources/Data/models/SessionTabGroup.swift \
  /ios/brave-ios/Sources/Data/models/SessionWindow.swift \
  /ios/brave-ios/Sources/Data/models/RecentlyClosed.swift \
  /ios/brave-ios/Sources/Data/models/RecentSearches.swift \
  /ios/brave-ios/Sources/Data/models/Domain.swift \
  /ios/brave-ios/Sources/Data/models/WalletUserAsset.swift \
  /ios/brave-ios/Sources/Data/models/WalletUserAssetGroup.swift \
  /ios/brave-ios/Sources/Data/models/WalletUserAssetBalance.swift \
  /ios/brave-ios/Sources/Data/models/Model.xcdatamodeld/Model37.xcdatamodel/contents \
  /ios/brave-ios/Sources/BraveWallet/Keychain.swift \
  /ios/brave-ios/Sources/BraveWallet/WalletProviderPermissionRequestsManager.swift \
  /ios/brave-ios/Sources/BraveWallet/WalletProviderAccountCreationManager.swift \
  /ios/brave-ios/Sources/BraveWallet/Crypto/Stores/KeyringStore.swift \
  /ios/brave-ios/Sources/Preferences/Preferences.swift
git -C "$core" checkout --quiet HEAD
git -C "$core" apply \
  --include=ios/app/brave_core_main.mm \
  --include=ios/app/brave_core_main.h \
  --include=ios/brave-ios/App/iOS/Delegates/SceneDelegate.swift \
  --include=ios/brave-ios/Sources/Brave/Frontend/Browser/TabManager.swift \
  --include=ios/brave-ios/Sources/Brave/Frontend/Browser/UserScriptManager.swift \
  --include=ios/brave-ios/Sources/Brave/Frontend/Browser/Search/QuickSearch/QuickSearchOrder.swift \
  --include=ios/brave-ios/Sources/Brave/Frontend/Browser/Search/SearchEngines.swift \
  --include=ios/brave-ios/Sources/Data/models/DataController.swift \
  --include=ios/brave-ios/Sources/Data/models/InMemoryDataController.swift \
  --include=ios/brave-ios/Sources/Data/models/CRUDProtocols.swift \
  --include=ios/brave-ios/Sources/Data/models/SessionTab.swift \
  --include=ios/brave-ios/Sources/Data/models/SessionTabGroup.swift \
  --include=ios/brave-ios/Sources/Data/models/RecentlyClosed.swift \
  --include=ios/brave-ios/Sources/Data/models/RecentSearches.swift \
  --include=ios/brave-ios/Sources/Data/models/Domain.swift \
  --include=ios/brave-ios/Sources/Data/models/WalletUserAsset.swift \
  --include=ios/brave-ios/Sources/Data/models/WalletUserAssetGroup.swift \
  --include=ios/brave-ios/Sources/Data/models/WalletUserAssetBalance.swift \
  --include=ios/brave-ios/Sources/BraveWallet/Crypto/Stores/KeyringStore.swift \
  --include=ios/brave-ios/Sources/BraveWallet/WalletProviderPermissionRequestsManager.swift \
  --include=ios/brave-ios/Sources/BraveWallet/WalletProviderAccountCreationManager.swift \
  --include=ios/brave-ios/Sources/Preferences/Preferences.swift \
  "$workspace/mobile/patches/ios.patch"
