import Foundation

@main
struct ProfileTests {
  static func rejects(_ operation: () throws -> Void) {
    do {
      try operation()
      fatalError("unexpectedly accepted an invalid operation")
    } catch {}
  }

  static func main() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("profiles.json")
    var catalog = try BrowserProfileSession.read(from: url)
    let original = catalog.selection
    precondition(original.id == nil && original.databaseName == "Brave.sqlite")
    precondition(original.defaultsSuite == nil)
    rejects { _ = try catalog.add(" \n ") }
    rejects { _ = try catalog.add("two\nlines") }
    rejects { _ = try catalog.add(String(repeating: "A", count: 41)) }
    let work = try catalog.add("  Trabalho  ")
    let other = try catalog.add("../Test 🧑‍💻")
    let legacyWindow: [String: Any] = ["WindowID": "personal-window", "extra": "preserved"]
    precondition(ProfileWindowMapping.windowID(in: legacyWindow, for: original) == "personal-window")
    precondition(ProfileWindowMapping.windowID(in: legacyWindow, for: work) == nil)
    let workWindow = ProfileWindowMapping.assigning(
      windowID: "work-window", to: work, in: legacyWindow
    )
    precondition(ProfileWindowMapping.windowID(in: workWindow, for: original) == "personal-window")
    precondition(ProfileWindowMapping.windowID(in: workWindow, for: work) == "work-window")
    let returnedWindow = ProfileWindowMapping.assigning(
      windowID: "personal-window", to: original, in: workWindow
    )
    precondition(ProfileWindowMapping.windowID(in: returnedWindow, for: work) == "work-window")
    precondition(returnedWindow["extra"] as? String == "preserved")
    let runningProfile = BrowserProfileSession.current
    BrowserProfileSession.setCurrent(work)
    precondition(BrowserProfileSession.current.id == work.id)
    BrowserProfileSession.setCurrent(runningProfile)
    precondition(BrowserProfileSession.current.id == runningProfile.id)
    precondition(work.name == "Trabalho" && work.id != other.id)
    precondition(!other.databaseName.contains("/") && work.databaseName != other.databaseName)
    precondition(work.defaultsSuite != other.defaultsSuite)
    rejects { _ = try catalog.add("trabalho") }
    rejects { try catalog.select(UUID()) }
    try catalog.rename(work.id, to: "Gabinete")
    try catalog.select(work.id)
    precondition(catalog.selection.databaseName == work.databaseName)
    try BrowserProfileSession.save(catalog, to: url)
    var next = try BrowserProfileSession.read(from: url)
    precondition(next == catalog && next.selection.name == "Gabinete")
    rejects { try next.remove(nil, runningID: work.id) }
    rejects { try next.remove(work.id, runningID: nil) }
    try next.select(nil)
    rejects { try next.remove(work.id, runningID: work.id) }
    try next.remove(work.id, runningID: nil)
    precondition(next.selection == original && next.profiles.count == 2)
    rejects { _ = try MobileProfiles.restore(Data(#"{"profiles":[]}"#.utf8)) }
    rejects { _ = try MobileProfiles.restore(Data(#"{"profiles":[{"name":"a"},{"name":"b"}]}"#.utf8)) }
    rejects { _ = try MobileProfiles.restore(Data("bad".utf8)) }
    print("iOS profile catalogue tests passed")
  }
}
