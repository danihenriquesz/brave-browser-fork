// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import ProfileLoaderBridge

func checkProfileLoaderBridge(core: BraveCoreMain, identifier: UUID?) async {
  let _: BraveProfileController? = await core.prepareMobileProfile(identifier: identifier)
  let _: Bool = core.activatePreparedMobileProfile(identifier: identifier)
  let _: Bool = core.releasePreparedMobileProfile(identifier: identifier)
}
