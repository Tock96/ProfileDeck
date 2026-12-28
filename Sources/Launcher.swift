import AppKit
import ImageIO
import Security

enum Artwork {
  static let colors: [Int] = [
    0x386EEB, 0x7553DD, 0x048674, 0xD14F24, 0xC22F61, 0x277FAD, 0x92702B, 0x37405A,
  ]
  static func color(_ index: Int) -> NSColor {
    let value = colors[index]
    return NSColor(
      srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
      blue: CGFloat(value & 255) / 255, alpha: 1)
  }
  static func badge(_ p: Profile, paths: Layout) -> NSImage {
    if p.isMain { return NSWorkspace.shared.icon(forFile: paths.source(Preferences()).path) }
    if let id = p.customIcon, let image = NSImage(contentsOf: paths.art(p, id)) { return image }
    let ink = color(p.color)
    let text = p.initial
    let badge = NSImage(size: NSSize(width: 512, height: 512), flipped: false) { _ in
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      let tile = NSBezierPath(
        roundedRect: NSRect(x: 50, y: 50, width: 412, height: 412), xRadius: 94, yRadius: 94)
      let shade = NSShadow()
      shade.shadowColor = NSColor.black.withAlphaComponent(0.22)
      shade.shadowOffset = NSSize(width: 0, height: -7)
      shade.shadowBlurRadius = 14
      shade.set()
      ink.setFill()
      tile.fill()
      NSShadow().set()
      NSGradient(
        starting: ink.blended(withFraction: 0.18, of: .white) ?? ink,
        ending: ink.blended(withFraction: 0.18, of: .black) ?? ink)?.draw(in: tile, angle: -72)
      NSColor.white.withAlphaComponent(0.25).setStroke()
      tile.lineWidth = 3
      tile.stroke()
      var attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 240, weight: .bold), .foregroundColor: NSColor.white,
      ]
      let width = text.size(withAttributes: attributes).width
      if width > 320 {
        attributes[.font] = NSFont.systemFont(ofSize: 240 * 320 / width, weight: .bold)
      }
      let size = text.size(withAttributes: attributes)
      text.draw(
        at: NSPoint(x: 256 - size.width / 2, y: 258 - size.height / 2), withAttributes: attributes)
      return true
    }
    // Resolve AppKit drawing on the UI thread before the installer uses the icon.
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0), let ctx = NSGraphicsContext(bitmapImageRep: bitmap)
    else { return badge }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    badge.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
    NSGraphicsContext.restoreGraphicsState()
    let result = NSImage(size: badge.size)
    bitmap.size = badge.size
    result.addRepresentation(bitmap)
    return result
  }
  // Decode only one bounded frame, then re-encode without file metadata.
  static func importPNG(_ url: URL) throws -> Data {
    let error = Problem(
      tr(
        "Choose a valid PNG, JPEG or ICNS file up to 16 MB.",
        "Выбери PNG, JPEG или ICNS размером до 16 МБ."))
    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size <= 16 * 1024 * 1024,
      let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0
    else { throw error }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceThumbnailMaxPixelSize: 1024,
      kCGImageSourceCreateThumbnailWithTransform: true,
    ]
    let frames = CGImageSourceGetCount(source)
    guard frames <= 64 else { throw error }
    func width(_ i: Int) -> Int {
      let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
      return properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
    }
    let largest = (0..<frames).max { width($0) < width($1) } ?? 0
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, largest, options as CFDictionary),
      let c = CGContext(
        data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw error }
    let scale = 1024 / CGFloat(max(image.width, image.height))
    let w = CGFloat(image.width) * scale
    let h = CGFloat(image.height) * scale
    c.interpolationQuality = .high
    c.draw(image, in: CGRect(x: (1024 - w) / 2, y: (1024 - h) / 2, width: w, height: h))
    let data = NSMutableData()
    guard let raster = c.makeImage(),
      let out = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
    else { throw error }
    CGImageDestinationAddImage(out, raster, nil)
    guard CGImageDestinationFinalize(out) else { throw error }
    return data as Data
  }
}

struct Client {
  static let identifier = "com.openai.codex"
  static func metadata(_ url: URL) -> [String: Any]? {
    guard let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")) else {
      return nil
    }
    return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
  }
  static func build(_ url: URL) -> String? {
    guard let info = metadata(url), info["CFBundleIdentifier"] as? String == identifier,
      info["CFBundleExecutable"] as? String == "ChatGPT"
    else { return nil }
    return info["CFBundleVersion"] as? String
  }
  static func verify(_ url: URL) throws {
    var staticCode: SecStaticCode?
    var requirement: SecRequirement?
    let rule =
      #"anchor apple generic and identifier "com.openai.codex" and certificate leaf[subject.OU] = "2DC432GLL2""#
    guard build(url) != nil,
      SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess,
      let code = staticCode,
      SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
      let req = requirement, SecStaticCodeCheckValidity(code, [], req) == errSecSuccess
    else {
      throw Problem(
        tr(
          "Cannot verify ChatGPT. Choose the official ChatGPT desktop app in Settings.",
          "Не удалось проверить ChatGPT. Выбери официальное приложение в настройках."))
    }
  }
  static func running(_ p: Profile, paths: Layout, source: URL) -> NSRunningApplication? {
    let target = paths.target(p, source).resolvingSymlinksInPath()
    if let pid = paths.lockPID(p), let app = NSRunningApplication(processIdentifier: pid),
      !app.isTerminated, app.bundleIdentifier == identifier,
      app.bundleURL?.resolvingSymlinksInPath().path == target.path
    {
      return app
    }
    if !p.isMain {
      return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
        .first { !$0.isTerminated && $0.bundleURL?.resolvingSymlinksInPath().path == target.path }
    }
    return nil
  }

  // A direct launch from a pinned Dock item can omit per-profile arguments.
  static func confirm(_ p: Profile, paths: Layout, pid: pid_t) throws {
    guard paths.lockPID(p) == pid else {
      throw Problem(
        tr(
          "Cannot confirm this window’s profile. Quit that ChatGPT window with ⌘Q, then open the profile from ProfileDeck.",
          "Не удалось подтвердить профиль окна. Заверши этот ChatGPT через ⌘Q и открой профиль из ProfileDeck."
        ))
    }
  }

  static func prepare(_ p: Profile, source: URL, storage: Storage, image: NSImage?) throws {
    let paths = storage.paths
    let files = storage.files
    let source = source.resolvingSymlinksInPath()
    guard !source.path.hasPrefix(paths.root.resolvingSymlinksInPath().path + "/"),
      let build = build(source)
    else {
      throw Problem(
        tr(
          "Select the original ChatGPT.app in Settings.",
          "Выбери оригинальный ChatGPT.app в настройках."))
    }
    try verify(source)
    if p.isMain { return }
    try storage.prepareFolders(p)
    let app = paths.copy(p)
    let dir = paths.folder(p)
    let record = dir.appendingPathComponent("managed-build.txt")
    let expected = Data((p.id.uuidString + "\n" + build + "\n" + p.revision).utf8)
    let hasCopy = files.fileExists(atPath: app.path)
    if hasCopy {
      guard storage.owned(app, directory: true), storage.owned(record, directory: false),
        let stamp = try? Data(contentsOf: record),
        stamp.starts(with: Data((p.id.uuidString + "\n").utf8))
      else {
        throw Problem(
          tr(
            "An unmanaged app already exists here. No files changed.",
            "В папке уже есть чужое приложение. Файлы не изменены."))
      }
      try verify(app)
      if stamp == expected, Self.build(app) == build,
        files.fileExists(atPath: app.appendingPathComponent("Icon\r").path)
      {
        return
      }
    }
    let stage = dir.appendingPathComponent(".install-\(UUID().uuidString).app", isDirectory: true)
    defer { try? files.removeItem(at: stage) }
    try files.copyItem(at: source, to: stage)
    try verify(stage)
    guard Self.build(stage) == build, let image,
      NSWorkspace.shared.setIcon(image, forFile: stage.path),
      files.fileExists(atPath: stage.appendingPathComponent("Icon\r").path)
    else {
      throw Problem(
        tr(
          "Could not apply the icon. Try a different image or a color.",
          "Не удалось установить значок. Попробуй другое изображение или цвет."))
    }
    try verify(stage)
    guard running(p, paths: paths, source: source) == nil else {
      throw Problem(tr("This profile is already running.", "Профиль уже запущен."))
    }
    if hasCopy {
      guard renameatx_np(AT_FDCWD, stage.path, AT_FDCWD, app.path, UInt32(RENAME_SWAP)) == 0 else {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
      }
    } else {
      try storage.write(Data((p.id.uuidString + "\npending").utf8), record)
      try files.moveItem(at: stage, to: app)
    }
    try storage.write(expected, record)
  }

  static func launch(_ p: Profile, source: URL, storage: Storage, image: NSImage?) throws {
    let paths = storage.paths
    try prepare(p, source: source, storage: storage, image: image)
    let target = paths.target(p, source)
    try verify(target)
    if let existing = running(p, paths: paths, source: source) {
      try confirm(p, paths: paths, pid: existing.processIdentifier)
      return
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    process.arguments = paths.arguments(p, source: source)
    var env = ProcessInfo.processInfo.environment
    for key in ["CODEX_HOME", "CODEX_ELECTRON_USER_DATA_PATH", "ELECTRON_RUN_AS_NODE"] {
      env.removeValue(forKey: key)
    }
    process.environment = env
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      throw Problem(tr("macOS could not start ChatGPT.", "macOS не смогла открыть ChatGPT."))
    }
    let end = Date().addingTimeInterval(25)
    repeat {
      if let pid = paths.lockPID(p),
        running(p, paths: paths, source: source)?.processIdentifier == pid
      {
        return
      }
      Thread.sleep(forTimeInterval: 0.35)
    } while Date() < end
    throw Problem(
      tr(
        "Could not confirm the profile. Check the account shown in ChatGPT before using it.",
        "Не удалось подтвердить профиль. Проверь аккаунт в ChatGPT перед работой."))
  }
}
