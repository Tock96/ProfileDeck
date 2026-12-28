import Darwin
import Foundation

func tr(_ en: String, _ ru: String) -> String {
  let preference = UserDefaults.standard.string(forKey: "Language") ?? "auto"
  return
    (preference == "ru"
    || (preference == "auto" && Locale.preferredLanguages.first?.hasPrefix("ru") == true)) ? ru : en
}

struct Problem: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

struct Profile: Identifiable, Codable, Equatable {
  static let mainID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
  var id = UUID()
  var name: String
  var color = 0
  var customIcon: UUID?
  var key = 0
  var onStart = false
  var archived = false
  var browser = "Google Chrome"

  var isMain: Bool { id == Self.mainID }
  var initial: String { String(name.prefix(1)).uppercased().prefix(1).description }
  var revision: String { customIcon?.uuidString ?? "2-\(color)-\(initial)" }
  var shortcut: String { key == 0 ? "" : "⌥⌘\(key)" }
}

struct Preferences: Codable, Equatable {
  var profiles: [Profile] = [
    Profile(id: Profile.mainID, name: tr("Personal", "Личный"), key: 1),
    Profile(name: tr("Work", "Рабочий"), color: 1, key: 2),
  ]
  var compact = true
  var hotkeys = true
  var appPath: String?
  var visible: [Profile] { profiles.filter { !$0.archived } }

  func validate() throws {
    guard profiles.first?.isMain == true, profiles.first?.archived == false,
      Set(profiles.map(\.id)).count == profiles.count,
      profiles.allSatisfy({ (0...9).contains($0.key) && (0..<8).contains($0.color) })
    else {
      throw Problem(tr("Invalid profile settings.", "Некорректные настройки профилей."))
    }
    let names = visible.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    guard
      names.allSatisfy({
        !$0.isEmpty && $0.count <= 32 && $0.rangeOfCharacter(from: .controlCharacters) == nil
      }),
      Set(names).count == names.count
    else {
      throw Problem(
        tr(
          "Use distinct names of 1–32 characters.", "Нужны разные имена длиной от 1 до 32 символов."
        ))
    }
    let keys = visible.map(\.key).filter { $0 != 0 }
    guard Set(keys).count == keys.count else {
      throw Problem(tr("This shortcut is already assigned.", "Это сочетание уже занято."))
    }
  }

  mutating func add() -> UUID {
    var i = 1
    var name = ""
    repeat {
      i += 1
      name = tr("Profile", "Профиль") + " \(i)"
    } while visible.contains { $0.name.lowercased() == name.lowercased() }
    let key = (1...9).first { k in !visible.contains { $0.key == k } } ?? 0
    let item = Profile(name: name, color: profiles.count % 8, key: key)
    profiles.append(item)
    return item.id
  }
}

struct Layout {
  let home: URL
  init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }
  var support: URL { home.appendingPathComponent("Library/Application Support", isDirectory: true) }
  var root: URL { support.appendingPathComponent("ProfileDeck", isDirectory: true) }
  var settings: URL { root.appendingPathComponent("profiles.json") }
  func folder(_ p: Profile) -> URL {
    root.appendingPathComponent(p.id.uuidString, isDirectory: true)
  }
  func data(_ p: Profile) -> URL {
    p.isMain
      ? support.appendingPathComponent("Codex") : folder(p).appendingPathComponent("UserData")
  }
  func config(_ p: Profile) -> URL {
    p.isMain ? home.appendingPathComponent(".codex") : folder(p).appendingPathComponent("Home")
  }
  func copy(_ p: Profile) -> URL {
    folder(p).appendingPathComponent("ChatGPT.app", isDirectory: true)
  }
  func art(_ p: Profile, _ id: UUID) -> URL {
    folder(p).appendingPathComponent(id.uuidString + ".png")
  }
  func source(_ settings: Preferences) -> URL {
    if let path = settings.appPath { return URL(fileURLWithPath: path, isDirectory: true) }
    let system = URL(fileURLWithPath: "/Applications/ChatGPT.app", isDirectory: true)
    let local = home.appendingPathComponent("Applications/ChatGPT.app", isDirectory: true)
    return !FileManager.default.fileExists(atPath: system.path)
      && FileManager.default.fileExists(atPath: local.path) ? local : system
  }
  func target(_ p: Profile, _ source: URL) -> URL { p.isMain ? source : copy(p) }

  func arguments(_ p: Profile, source: URL) -> [String] {
    if p.isMain { return ["-n", source.path] }
    return [
      "-n", "--env", "CODEX_HOME=" + config(p).path,
      "--env", "CODEX_ELECTRON_USER_DATA_PATH=" + data(p).path,
      copy(p).path, "--args", "--user-data-dir=" + data(p).path,
    ]
  }
  func finicky(_ p: Profile, source: URL) -> String {
    func quoted(_ value: String) -> String {
      String(decoding: try! JSONEncoder().encode(value), as: UTF8.self).replacingOccurrences(
        of: "\\/", with: "/")
    }
    return """
      {
        match: (url, { opener }) => {
          const app = \(quoted(target(p,source).path));
          const path = opener?.path ?? "";
          return path === app || path.startsWith(app + "/");
        },
        browser: \(quoted(p.browser)),
      },
      """
  }
  func lockPID(_ p: Profile) -> Int32? {
    let lock = data(p).appendingPathComponent("SingletonLock")
    guard let name = try? FileManager.default.destinationOfSymbolicLink(atPath: lock.path),
      !name.contains("/"), let last = name.split(separator: "-").last, let pid = Int32(last),
      pid > 1
    else { return nil }
    return pid
  }
}

// Only UUIDs, never user-entered labels, participate in storage paths.
struct Storage {
  let paths: Layout
  let files = FileManager.default
  func owned(_ url: URL, directory: Bool) -> Bool {
    var info = stat()
    return lstat(url.path, &info) == 0 && info.st_uid == getuid()
      && (info.st_mode & S_IFMT) == (directory ? S_IFDIR : S_IFREG)
      && (directory || info.st_nlink == 1)
  }
  func directory(_ url: URL) throws {
    var info = stat()
    if lstat(url.path, &info) != 0 && errno == ENOENT {
      try files.createDirectory(
        at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }
    guard owned(url, directory: true) else {
      throw Problem(tr("Unsafe profile directory.", "Недопустимая папка профиля."))
    }
  }
  func write(_ bytes: Data, _ file: URL) throws {
    guard owned(file.deletingLastPathComponent(), directory: true) else {
      throw Problem("Invalid parent directory")
    }
    var info = stat()
    guard (lstat(file.path, &info) != 0 && errno == ENOENT) || owned(file, directory: false) else {
      throw Problem("Unsafe destination")
    }
    try bytes.write(to: file, options: .atomic)
    try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
  }
  func load() throws -> Preferences {
    try directory(paths.root)
    if !files.fileExists(atPath: paths.settings.path) {
      let first = Preferences()
      try save(first)
      return first
    }
    guard owned(paths.settings, directory: false) else { throw Problem("Invalid profiles.json") }
    let p = try JSONDecoder().decode(Preferences.self, from: Data(contentsOf: paths.settings))
    try p.validate()
    return p
  }
  func save(_ preferences: Preferences) throws {
    try preferences.validate()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try write(encoder.encode(preferences), paths.settings)
  }
  func prepareFolders(_ p: Profile) throws {
    guard !p.isMain else { return }
    for url in [paths.root, paths.folder(p), paths.config(p), paths.data(p)] { try directory(url) }
    let config = paths.config(p).appendingPathComponent("config.toml")
    if !files.fileExists(atPath: config.path) {
      try write(Data("[desktop]\ndock-icon-preference = \"app-default\"\n".utf8), config)
    }
  }
}
