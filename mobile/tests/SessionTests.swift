// Launch this test in fresh Linux processes so each one reads the chosen profile once.
// An isolated XDG data directory keeps these checks away from any real application data.
import Foundation

@main
struct SessionTests {
  static func main() throws {
    let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    precondition(BrowserProfileSession.catalogueURL.deletingLastPathComponent().path == directory.path)
    let session = BrowserProfileSession.current
    var catalog = try BrowserProfileSession.read()
    precondition(catalog.selection == session)
    let file = directory.appendingPathComponent(session.databaseName)
    let preferences = UserDefaults(suiteName: session.defaultsSuite ?? "test.personal")!
    let key = "test-marker"
    let phase = CommandLine.arguments[2]
    func write(_ value: String) throws {
      precondition(!FileManager.default.fileExists(atPath: file.path))
      precondition(preferences.string(forKey: key) == nil)
      try Data(value.utf8).write(to: file)
      preferences.set(value, forKey: key)
      precondition(preferences.synchronize())
    }
    func check(_ value: String) throws {
      let persisted = try String(contentsOf: file, encoding: .utf8)
      precondition(persisted == value && preferences.string(forKey: key) == value)
    }
    switch phase {
    case "initial":
      precondition(session.id == nil && session.walletPasswordKey == "brave-wallet-password")
      try write("personal")
      let first = try catalog.add("Trabalho")
      let second = try catalog.add("Viagens")
      precondition(first.walletPasswordKey != second.walletPasswordKey)
      precondition(first.searchEnginesURL != second.searchEnginesURL)
      try catalog.select(first.id)
    case "first":
      precondition(session.name == "Trabalho")
      try write("work")
      try catalog.rename(session.id, to: "Gabinete")
      try catalog.select(catalog.profiles[2].id)
    case "second":
      precondition(session.name == "Viagens")
      try write("travel")
      try catalog.select(catalog.profiles[1].id)
    case "return":
      precondition(session.name == "Gabinete")
      try check("work")
      try catalog.select(nil)
    case "original":
      precondition(session.id == nil)
      try check("personal")
    default:
      fatalError("Unknown phase")
    }
    try BrowserProfileSession.save(catalog)
    precondition(BrowserProfileSession.current == session)
    print("Session passed:", phase)
  }
}
