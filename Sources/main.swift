import AppKit

if CommandLine.arguments.contains("--version") {
  print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
  exit(0)
}
let app = NSApplication.shared
let delegate = Deck()
app.setActivationPolicy(.accessory)
app.delegate = delegate
let mainMenu = NSMenu()
let appMenu = mainMenu.addItem(withTitle: "ProfileDeck", action: nil, keyEquivalent: "")
appMenu.submenu = NSMenu()
appMenu.submenu?.addItem(
  withTitle: tr("Quit ProfileDeck", "Завершить ProfileDeck"),
  action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
let edit = mainMenu.addItem(withTitle: tr("Edit", "Правка"), action: nil, keyEquivalent: "")
edit.submenu = NSMenu()
for (name, command, key) in [
  (tr("Undo", "Отменить"), "undo:", "z"), (tr("Cut", "Вырезать"), "cut:", "x"),
  (tr("Copy", "Скопировать"), "copy:", "c"), (tr("Paste", "Вставить"), "paste:", "v"),
  (tr("Select all", "Выбрать всё"), "selectAll:", "a"),
] {
  edit.submenu?.addItem(withTitle: name, action: NSSelectorFromString(command), keyEquivalent: key)
}
app.mainMenu = mainMenu
app.delegate = delegate
app.run()
