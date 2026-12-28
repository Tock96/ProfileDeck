import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

final class Deck: NSObject, NSApplicationDelegate, NSMenuDelegate, ObservableObject {
  let storage = Storage(paths: Layout())
  var paths: Layout { storage.paths }
  @Published private(set) var settings = Preferences()
  @Published var selection: UUID? = nil
  @Published var active: UUID?
  @Published var running = Set<UUID>()
  @Published var opening = Set<UUID>()
  @Published var registered = Set<Int>()
  @Published var message = ""
  @Published var language = UserDefaults.standard.string(forKey: "Language") ?? "auto"
  @Published var login = false
  var source: URL { paths.source(settings) }
  private var window: NSWindow?
  private var status: NSStatusItem!
  private let menu = NSMenu()
  private var refs: [EventHotKeyRef] = []
  private let queue = DispatchQueue(label: "ProfileDeck.prepare", qos: .userInitiated)
  private var initialized = false
  private var tracking = false
  private var icons: [UUID: NSImage] = [:]
  var current: Profile? { settings.visible.first { $0.id == selection } }
  func applicationDidFinishLaunching(_ notification: Notification) {
    let first = !FileManager.default.fileExists(atPath: paths.settings.path)
    do { settings = try storage.load() } catch {
      let alert = NSAlert(error: error)
      alert.informativeText += "\n" + paths.settings.path
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
      NSApp.terminate(nil)
      return
    }
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status.button?.setAccessibilityLabel("ProfileDeck")
    menu.delegate = self
    menu.autoenablesItems = false
    menu.minimumWidth = 240
    status.menu = menu
    let nc = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didActivateApplicationNotification,
      NSWorkspace.didTerminateApplicationNotification, NSWorkspace.didLaunchApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      nc.addObserver(self, selector: #selector(refresh), name: name, object: nil)
    }
    installKeys()
    bindKeys()
    refresh()
    login = SMAppService.mainApp.status == .enabled
    selection = settings.visible.dropFirst().first?.id ?? settings.visible.first?.id
    initialized = true
    if first || Client.build(source) == nil { showWindow() } else { startFavorites() }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if initialized { showWindow() }
    return true
  }
  func applicationWillTerminate(_ notification: Notification) {
    refs.forEach { UnregisterEventHotKey($0) }
  }
  func commit(_ change: (inout Preferences) -> Void) {
    var next = settings
    change(&next)
    do {
      try storage.save(next)
      let rebind =
        settings.hotkeys != next.hotkeys || settings.visible.map(\.key) != next.visible.map(\.key)
      settings = next
      icons.removeAll()
      if rebind { bindKeys() }
      refresh()
    } catch { fail(error.localizedDescription) }
  }
  func edit(_ p: Profile, _ change: (inout Profile) -> Void) {
    commit { settings in
      if let index = settings.profiles.firstIndex(where: { $0.id == p.id }) {
        change(&settings.profiles[index])
      }
    }
  }
  func icon(_ p: Profile) -> NSImage {
    if let icon = icons[p.id] { return icon }
    let image =
      p.isMain ? NSWorkspace.shared.icon(forFile: source.path) : Artwork.badge(p, paths: paths)
    icons[p.id] = image
    return image
  }
  func add() {
    var id: UUID?
    commit { id = $0.add() }
    if settings.visible.contains(where: { $0.id == id }) {
      selection = id
      rename()
    }
  }
  func rename() {
    guard let p = current else { return }
    let dialog = NSAlert()
    dialog.messageText = tr("Profile name", "Имя профиля")
    dialog.informativeText = tr(
      "Only this device uses the name.", "Имя используется только на этом Mac.")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 285, height: 26))
    field.stringValue = p.name
    dialog.accessoryView = field
    dialog.addButton(withTitle: tr("Save", "Сохранить"))
    dialog.addButton(withTitle: tr("Cancel", "Отмена"))
    dialog.window.initialFirstResponder = field
    if dialog.runModal() == .alertFirstButtonReturn {
      edit(p) { $0.name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
  }
  func archive(_ p: Profile) {
    guard !p.isMain, !running.contains(p.id), !opening.contains(p.id) else { return }
    let alert = NSAlert()
    alert.messageText = tr("Archive “\(p.name)”?", "В архив «\(p.name)»?")
    alert.informativeText = tr(
      "Your data and login stay on this Mac. Restore the profile from Settings.",
      "Данные и вход на этом Mac сохранятся. Вернуть профиль можно в настройках.")
    alert.addButton(withTitle: tr("Archive", "В архив"))
    alert.addButton(withTitle: tr("Cancel", "Отмена"))
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    edit(p) {
      $0.archived = true
      $0.key = 0
      $0.onStart = false
    }
    selection = settings.visible.first?.id
  }
  func restore(_ p: Profile) {
    var name = p.name
    var i = 1
    while settings.visible.contains(where: { $0.name.lowercased() == name.lowercased() }) {
      i += 1
      name = String(p.name.prefix(24)) + " \(i)"
    }
    edit(p) {
      $0.archived = false
      $0.name = name
    }
    selection = p.id
  }
  func importImage(_ p: Profile) {
    guard !p.isMain else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.png, .jpeg, .icns]
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let bytes = try Artwork.importPNG(url)
      let id = UUID()
      try storage.directory(paths.folder(p))
      try storage.write(bytes, paths.art(p, id))
      edit(p) { $0.customIcon = id }
    } catch { fail(error.localizedDescription) }
  }
  func chooseSource() {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.applicationBundle]
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let url = panel.url?.resolvingSymlinksInPath() else { return }
    guard Client.build(url) != nil, !url.path.hasPrefix(paths.root.path + "/") else {
      fail(tr("Select the original ChatGPT.app.", "Выбери оригинальный ChatGPT.app."))
      return
    }
    commit { $0.appPath = url.path }
  }
  func loginItem(_ enable: Bool) {
    do {
      if enable {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      if SMAppService.mainApp.status == .requiresApproval {
        fail(
          tr(
            "Approve ProfileDeck in System Settings → Login Items.",
            "Разреши запуск ProfileDeck в настройках macOS → Объекты входа."))
      }
    } catch { fail(error.localizedDescription) }
    login = SMAppService.mainApp.status == .enabled
  }
  func setLanguage(_ value: String) {
    UserDefaults.standard.set(value, forKey: "Language")
    language = value
    refresh()
  }
  @objc func refresh() {
    var ids = Set<UUID>()
    var front: UUID?
    let focus = NSWorkspace.shared.frontmostApplication?.processIdentifier
    for p in settings.visible {
      if let app = Client.running(p, paths: paths, source: source) {
        ids.insert(p.id)
        if app.processIdentifier == focus && paths.lockPID(p) == focus { front = p.id }
      }
    }
    if running != ids { running = ids }
    if active != front { active = front }
    guard !tracking, let button = status?.button else { return }
    let selected = settings.visible.first { $0.id == active }
    let symbol = opening.isEmpty ? "rectangle.stack.fill" : "hourglass"
    button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ProfileDeck")
    button.imagePosition = settings.compact ? .imageOnly : .imageLeading
    button.title =
      settings.compact ? "" : " " + String((selected?.name ?? "ProfileDeck").prefix(16))
    button.toolTip = "ProfileDeck"
  }
  @objc func showWindow() {
    if window == nil {
      let content = NSHostingController(rootView: SettingsView(deck: self))
      let w = NSWindow(contentViewController: content)
      w.title = "ProfileDeck"
      w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
      w.titlebarAppearsTransparent = true
      w.titleVisibility = .hidden
      w.isReleasedWhenClosed = false
      w.setContentSize(NSSize(width: 850, height: 574))
      w.center()
      window = w
    }
    login = SMAppService.mainApp.status == .enabled
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }
  func fail(_ text: String) {
    message = text
    showWindow()
  }
  func open(_ p: Profile) {
    guard !p.archived, !opening.contains(p.id) else { return }
    if let app = Client.running(p, paths: paths, source: source) {
      do { try Client.confirm(p, paths: paths, pid: app.processIdentifier) } catch {
        fail(error.localizedDescription)
        return
      }
      app.unhide()
      if !app.activate(options: [.activateAllWindows]) && !app.isActive {
        fail(tr("Select the running window in the Dock.", "Выбери окно в Dock."))
      }
      return
    }
    let source = self.source
    let storage = self.storage
    let image = p.isMain ? nil : icon(p)
    opening.insert(p.id)
    refresh()
    queue.async {
      do {
        try Client.launch(p, source: source, storage: storage, image: image)
        DispatchQueue.main.async {
          self.opening.remove(p.id)
          self.refresh()
        }
      } catch {
        DispatchQueue.main.async {
          self.opening.remove(p.id)
          self.refresh()
          self.fail(p.name + " — " + error.localizedDescription)
        }
      }
    }
  }
  @objc func startFavorites() {
    for p in settings.visible where p.onStart { open(p) }
  }
  @objc func clicked(_ sender: NSMenuItem) {
    let id = sender.representedObject as? UUID
    if let p = settings.visible.first(where: { $0.id == id }) {
      DispatchQueue.main.async { self.open(p) }
    }
  }
  @objc func quit() { NSApp.terminate(nil) }
  func statusText(_ p: Profile) -> String {
    if opening.contains(p.id) { return tr("Preparing…", "Запускается…") }
    if active == p.id { return tr("Active", "Активен") }
    return running.contains(p.id) ? tr("Running", "Открыт") : tr("Closed", "Закрыт")
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    guard !tracking else { return }
    refresh()
    menu.removeAllItems()
    menu.addItem(.sectionHeader(title: "ProfileDeck"))
    for p in settings.visible {
      let shortcut = registered.contains(p.key) ? String(p.key) : ""
      let row = NSMenuItem(title: p.name, action: #selector(clicked(_:)), keyEquivalent: shortcut)
      row.keyEquivalentModifierMask = [.option, .command]
      row.target = self
      row.representedObject = p.id
      row.state = active == p.id ? .on : .off
      row.isEnabled = !opening.contains(p.id)
      row.image = icon(p).copy() as? NSImage
      row.image?.size = NSSize(width: 30, height: 30)
      if #available(macOS 14.4, *) { row.subtitle = statusText(p) }
      menu.addItem(row)
    }
    menu.addItem(.separator())
    func action(_ title: String, _ handler: Selector) {
      let row = NSMenuItem(title: title, action: handler, keyEquivalent: "")
      row.target = self
      menu.addItem(row)
    }
    if settings.visible.contains(where: { $0.onStart }) {
      action(tr("Open startup profiles", "Открыть стартовые профили"), #selector(startFavorites))
    }
    action(tr("Profiles & settings…", "Профили и настройки…"), #selector(showWindow))
    action(tr("Quit ProfileDeck", "Завершить ProfileDeck"), #selector(quit))
  }
  func menuWillOpen(_ menu: NSMenu) {
    menuNeedsUpdate(menu)
    tracking = true
  }
  func menuDidClose(_ menu: NSMenu) {
    tracking = false
    DispatchQueue.main.async { self.refresh() }
  }

  private func installKeys() {
    var type = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, ptr in
        var key = EventHotKeyID()
        guard let event, let ptr,
          GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr, key.signature == 0x5044_4B59
        else { return OSStatus(eventNotHandledErr) }
        let deck = Unmanaged<Deck>.fromOpaque(ptr).takeUnretainedValue()
        let number = Int(key.id)
        DispatchQueue.main.async {
          if deck.registered.contains(number),
            let profile = deck.settings.visible.first(where: { $0.key == number })
          {
            deck.open(profile)
          }
        }
        return noErr
      }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), nil)
  }
  private func bindKeys() {
    refs.forEach { UnregisterEventHotKey($0) }
    refs = []
    registered = []
    guard settings.hotkeys else { return }
    let codes = [
      kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
      kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]
    for p in settings.visible where p.key > 0 {
      var ref: EventHotKeyRef?
      if RegisterEventHotKey(
        UInt32(codes[p.key]), UInt32(optionKey | cmdKey),
        EventHotKeyID(signature: 0x5044_4B59, id: UInt32(p.key)), GetApplicationEventTarget(), 0,
        &ref) == noErr, let ref
      {
        refs.append(ref)
        registered.insert(p.key)
      }
    }
  }
}
