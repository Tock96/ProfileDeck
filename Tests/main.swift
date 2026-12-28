import Foundation
import ImageIO

private var count = 0
func expect(_ ok: Bool, _ title: String) {
  precondition(ok, title)
  count += 1
  print("PASS", title)
}
func rejects(_ title: String, _ action: () throws -> Void) {
  do {
    try action()
    fatalError(title)
  } catch { expect(true, title) }
}

let fm = FileManager.default
let temp = fm.temporaryDirectory.appendingPathComponent("Profile Deck ' " + UUID().uuidString)
let paths = Layout(home: temp)
let store = Storage(paths: paths)
try fm.createDirectory(at: paths.support, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: temp) }
var settings = try store.load()
let source = temp.appendingPathComponent("ChatGPT.app")
let a = settings.profiles[0]
let b = settings.profiles[1]
expect(a.isMain && !b.isMain && settings.visible.count == 2, "first launch")
expect(!settings.profiles.contains(where: { $0.onStart }), "no automatic login on first run")
try store.prepareFolders(a)
expect(!fm.fileExists(atPath: paths.config(a).path), "original profile remains untouched")
try store.prepareFolders(b)
let config = paths.config(b).appendingPathComponent("config.toml")
expect(store.owned(config, directory: false), "profile defaults")
try store.write(Data("keep me".utf8), config)
try store.prepareFolders(b)
expect(
  try String(contentsOf: config, encoding: .utf8) == "keep me", "existing config remains untouched")
let id = settings.add()
let c = settings.profiles.last!
expect(id == c.id && c.key == 3, "add and assign shortcut")
expect(Set(settings.visible.map { paths.data($0) }).count == 3, "distinct user data")
expect(Set(settings.visible.map { paths.config($0) }).count == 3, "distinct configuration")
expect(paths.arguments(a, source: source) == ["-n", source.path], "primary launch")
let args = paths.arguments(b, source: source)
expect(
  args.contains("CODEX_HOME=" + paths.config(b).path)
    && args.contains("CODEX_ELECTRON_USER_DATA_PATH=" + paths.data(b).path)
    && args.last == "--user-data-dir=" + paths.data(b).path,
  "arguments preserve spaces as single values")
expect(args.contains(paths.copy(b).path) && !args.contains(source.path), "secondary launch")
settings.profiles[1].name = "../../Two 🪐"
expect(paths.data(settings.profiles[1]) == paths.data(b), "names cannot change paths")
let rule = paths.finicky(settings.profiles[1], source: source)
expect(
  rule.contains(paths.copy(b).path) && !rule.contains("../../") && !rule.contains("bundleId"),
  "safe Finicky rule")
settings.profiles[1].archived = true
try store.save(settings)
expect(try store.load() == settings && settings.visible.count == 2, "archive and reload")
expect(fm.fileExists(atPath: config.path), "archive preserves profile files")
settings.profiles[1].archived = false
try store.save(settings)
expect(try store.load().profiles.count == 3, "restore")
var bad = settings
bad.profiles[0].archived = true
rejects("cannot archive primary") { try store.save(bad) }
bad = settings
bad.profiles[1].key = 1
rejects("duplicate shortcuts rejected") { try store.save(bad) }
bad = settings
bad.profiles[1].name = a.name.uppercased()
rejects("duplicate names rejected") { try store.save(bad) }
bad = settings
bad.profiles[1].color = 99
rejects("invalid palette index rejected") { try store.save(bad) }
bad = settings
bad.profiles[1].id = a.id
rejects("invalid identity rejected") { try store.save(bad) }
try fm.createSymbolicLink(at: paths.folder(c), withDestinationURL: temp)
rejects("symlink profile root refused") { try store.prepareFolders(c) }
let lock = paths.data(b).appendingPathComponent("SingletonLock")
try fm.createSymbolicLink(atPath: lock.path, withDestinationPath: "mac-sample-1623")
expect(paths.lockPID(b) == 1623, "lock parsing")
try Client.confirm(b, paths: paths, pid: 1623)
rejects("different process refused") { try Client.confirm(b, paths: paths, pid: 1624) }
try fm.removeItem(at: lock)
rejects("direct launch without matching lock refused") {
  try Client.confirm(b, paths: paths, pid: 1623)
}
try fm.createSymbolicLink(atPath: lock.path, withDestinationPath: "/tmp/invalid-1623")
expect(paths.lockPID(b) == nil, "malformed lock rejected")
rejects("unsigned client refused") { try Client.verify(source) }
let icon = URL(fileURLWithPath: "build/AppIcon.icns")
let image = try Artwork.importPNG(icon)
let reader = CGImageSourceCreateWithData(image as CFData, nil)!
expect(
  CGImageSourceCreateImageAtIndex(reader, 0, nil)?.width == 1024,
  "icon decoding and standard canvas")
rejects("non-image import refused") { _ = try Artwork.importPNG(config) }
try store.write(Data("malformed".utf8), paths.settings)
rejects("unreadable configuration is never reset") { _ = try store.load() }
expect(
  try String(contentsOf: paths.settings, encoding: .utf8) == "malformed", "damaged file preserved")
print("\(count) tests passed")
