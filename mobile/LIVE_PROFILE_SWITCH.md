# Live profile switching: work in progress

This branch does not implement an end-to-end switch. The installed iOS build
still requires a restart, and Android still relaunches the browser. Do not
publish an IPA from this branch until the integration and device checks below
are complete.

The branch prepares separate iOS database queues, tab sessions and groups,
profile preferences, WebKit stores, wallet keychain keys, scene window IDs and
Chromium profile controllers. `ProfileSwitchCoordinator` defines the ordering,
rollback and cancellation contract, but no app backend calls it yet. The Mac
checks use real Foundation, Core Data and WebKit where possible; loader and
wallet tests use isolated adapters. They do not build or exercise the full app.

Remaining work:

- Implement the coordinator backend in the iOS app. Prepare the target first,
  capture every scene and its tabs, suspend the old profile, flush its writes,
  activate the target stores and controllers, and commit the catalogue only
  after the UI is ready. Restore the previous state on every failure.
- Preserve live regular and private tabs across a switch. Do not write private
  session data to disk unless the user explicitly enabled private persistence.
  Keep each profile's private WebKit store alive while its tabs are suspended.
- Audit work that survives a switch. Several Core Data models and callbacks
  still consult `DataController.shared` or global `Preferences` when they run.
  Bind the in-memory Core Data store to each profile as well.
  Preference observer filtering and profile-bound tab stores do not by
  themselves prevent a delayed callback from writing to the wrong profile.
  Other script helpers and background services may still read global values.
- Integrate per-profile state across all iPad scenes, CarPlay, search, news,
  wallet, sync, downloads and cleanup. Release inactive cached profiles safely
  before deleting one.
- Replace Android's process-wide data-directory selection and relaunch with a
  profile-aware lifecycle. Preserve and migrate the existing profile storage
  safely; changing cached Chromium paths in a running process is insufficient.
- Build the full app and test on iPhone, iPad and Android. Check existing data,
  cookies, private tabs, tab groups, sync, wallet, concurrent switches and
  failures. Keep a page with an unsaved form and a running script in each
  profile and verify that returning does not discard the open page or its state.

Only after these checks pass should a new IPA be built and published as the
sole release asset.
