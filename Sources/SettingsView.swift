import AppKit
import SwiftUI

private let indigo = Color(red: 0.36, green: 0.31, blue: 0.89)
private let panel = Color(nsColor: .controlBackgroundColor)

struct SettingsView: View {
  @ObservedObject var deck: Deck

  var body: some View {
    HStack(spacing: 0) {
      sidebar.frame(width: 236)
      Divider()
      Group {
        if let profile = deck.current {
          ProfileView(deck: deck, p: profile).id(profile.id)
        } else {
          GeneralView(deck: deck)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
    .frame(width: 850, height: 574).ignoresSafeArea()
    .tint(indigo)
    .alert(
      tr("ProfileDeck needs attention", "Проверь настройки"),
      isPresented: Binding(
        get: { !deck.message.isEmpty }, set: { if !$0 { deck.message = "" } })
    ) {
      Button("OK") { deck.message = "" }
    } message: {
      Text(deck.message)
    }
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 7) {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
        Text("ProfileDeck").font(.system(size: 19, weight: .bold, design: .rounded))
      }.padding(.top, 37).padding(.horizontal, 16)
      HStack {
        Text(tr("PROFILES", "ПРОФИЛИ")).font(.system(size: 10, weight: .semibold)).tracking(1.2)
          .foregroundStyle(.secondary)
        Spacer()
        Button {
          deck.add()
        } label: {
          Image(systemName: "plus.circle.fill").font(.system(size: 17)).foregroundStyle(indigo)
        }
        .buttonStyle(.plain).help(tr("Add profile", "Добавить профиль"))
      }.padding(.horizontal, 23).padding(.top, 24).padding(.bottom, 10)
      ScrollView {
        VStack(spacing: 4) {
          ForEach(deck.settings.visible) { p in
            Button {
              deck.selection = p.id
            } label: {
              HStack(spacing: 8) {
                Image(nsImage: deck.icon(p)).resizable().frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 3) {
                  Text(p.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                  HStack(spacing: 5) {
                    Circle().fill(
                      deck.opening.contains(p.id)
                        ? Color.orange
                        : deck.running.contains(p.id) ? Color.green : Color.secondary.opacity(0.45)
                    ).frame(width: 6, height: 6)
                    Text(deck.statusText(p)).font(.system(size: 11)).foregroundStyle(.secondary)
                  }
                }
                Spacer(minLength: 2)
                if deck.registered.contains(p.key) {
                  Text(p.shortcut).font(.system(size: 10, weight: .medium)).foregroundStyle(
                    .secondary)
                }
              }.padding(.horizontal, 10).frame(height: 54).contentShape(Rectangle())
                .background(
                  deck.selection == p.id ? indigo.opacity(0.15) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 11))
            }.buttonStyle(.plain)
          }
        }.padding(.horizontal, 11)
      }
      Divider().padding(.horizontal, 18).padding(.vertical, 12)
      Button {
        deck.selection = nil
      } label: {
        HStack {
          Image(systemName: "gearshape")
          Text(tr("Settings", "Настройки")).fontWeight(.medium)
          Spacer()
          Text("1.0").font(.caption).foregroundStyle(.secondary)
        }.padding(11).contentShape(Rectangle()).background(
          deck.selection == nil ? indigo.opacity(0.14) : Color.clear,
          in: RoundedRectangle(cornerRadius: 10))
      }.buttonStyle(.plain).padding(.horizontal, 12).padding(.bottom, 14)
    }.background(indigo.opacity(0.055)).background(Color(nsColor: .windowBackgroundColor))
  }
}

struct Box<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .padding(.horizontal, 16)
      .background(panel, in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
  }
}
struct Line<Content: View>: View {
  let title: String
  let detail: String
  @ViewBuilder let content: Content
  init(_ title: String, _ detail: String = "", @ViewBuilder content: () -> Content) {
    self.title = title
    self.detail = detail
    self.content = content()
  }
  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 13, weight: .medium))
        if !detail.isEmpty {
          Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            .truncationMode(.middle).help(detail)
        }
      }
      Spacer(minLength: 0)
      content
    }.frame(minHeight: 50)
  }
}
struct ProfileView: View {
  @ObservedObject var deck: Deck
  let p: Profile
  @State private var copied = false
  var busy: Bool { deck.opening.contains(p.id) }
  var live: Bool { deck.running.contains(p.id) }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      header
      if !p.isMain { appearance }
      controls
      routes
      if !p.isMain {
        Label(
          tr(
            "Open this profile from ProfileDeck. Check the account in ChatGPT.",
            "Запускай профиль из ProfileDeck. Проверяй аккаунт в ChatGPT."),
          systemImage: "info.circle"
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      HStack {
        if !p.isMain {
          Button(tr("Archive", "В архив")) { deck.archive(p) }.disabled(live || busy)
            .help(tr("Quit this profile before archiving.", "Закрой профиль перед архивацией."))
        }
        Spacer()
        Button(tr("Show in Finder", "Показать в Finder")) {
          NSWorkspace.shared.activateFileViewerSelecting([
            p.isMain ? deck.source : deck.paths.folder(p)
          ])
        }.disabled(
          !FileManager.default.fileExists(
            atPath: p.isMain ? deck.source.path : deck.paths.folder(p).path))
      }
    }.padding(.horizontal, 30).padding(.vertical, 26)
  }
  var header: some View {
    HStack(spacing: 13) {
      Image(nsImage: deck.icon(p)).resizable().frame(width: 76, height: 76)
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Text(p.name).font(.system(size: 23, weight: .bold, design: .rounded)).lineLimit(1)
          Button {
            deck.rename()
          } label: {
            Image(systemName: "pencil").foregroundStyle(.secondary)
          }
          .buttonStyle(.plain).disabled(busy).help(tr("Rename", "Переименовать"))
        }
        Text(
          p.isMain
            ? tr("Original ChatGPT", "Основной ChatGPT")
            : tr("Separate profile", "Отдельный профиль")
        ).font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Button {
        deck.open(p)
      } label: {
        HStack(spacing: 6) {
          if busy {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: live ? "arrow.up.right.square" : "arrow.up.right")
          }
          Text(
            busy
              ? tr("Preparing", "Запуск") : live ? tr("Switch", "Перейти") : tr("Open", "Открыть")
          ).fontWeight(.medium)
        }.frame(minWidth: 88)
      }.buttonStyle(.borderedProminent).controlSize(.large).disabled(busy)
    }
  }
  var appearance: some View {
    Box {
      Line(
        tr("Dock icon", "Значок в Dock"),
        live
          ? tr("Applies on the next launch.", "После перезапуска профиля.")
          : tr("Color or custom image", "Цвет или своё изображение")
      ) {
        Button(tr("Choose image…", "Выбрать файл…")) { deck.importImage(p) }
      }
      HStack(spacing: 13) {
        ForEach(0..<Artwork.colors.count, id: \.self) { n in
          Button {
            deck.edit(p) {
              $0.color = n
              $0.customIcon = nil
            }
          } label: {
            Circle().fill(Color(nsColor: Artwork.color(n))).frame(width: 24, height: 24)
              .overlay {
                if p.color == n && p.customIcon == nil {
                  Image(systemName: "checkmark").foregroundStyle(.white).fontWeight(.bold)
                }
              }
          }.buttonStyle(.plain).accessibilityLabel(tr("Color", "Цвет") + " \(n+1)")
        }
        Spacer()
        Text(p.customIcon == nil ? tr("Monogram", "Монограмма") : tr("Custom", "Свой значок"))
          .font(.caption).foregroundStyle(.secondary)
      }.padding(.bottom, 14)
    }.disabled(busy)
  }
  var controls: some View {
    Box {
      Line(tr("Keyboard shortcut", "Сочетание клавиш"), keyNote) {
        Picker(
          "", selection: Binding(get: { p.key }, set: { key in deck.edit(p) { $0.key = key } })
        ) {
          Text(tr("None", "Нет")).tag(0)
          ForEach(1...9, id: \.self) { k in
            Text("⌥⌘\(k)").tag(k).disabled(
              deck.settings.visible.contains { $0.key == k && $0.id != p.id })
          }
        }.labelsHidden().frame(width: 112).accessibilityLabel(tr("Shortcut", "Клавиши"))
      }
      Divider()
      Line(
        tr("Open with ProfileDeck", "Открывать с ProfileDeck"),
        tr("Start multiple profiles together.", "Можно включить для нескольких профилей.")
      ) {
        Toggle("", isOn: Binding(get: { p.onStart }, set: { v in deck.edit(p) { $0.onStart = v } }))
          .labelsHidden().toggleStyle(.switch)
      }
    }
  }
  var keyNote: String {
    if !deck.settings.hotkeys { return tr("Disabled in Settings", "Отключено в настройках") }
    if p.key != 0 && !deck.registered.contains(p.key) {
      return tr("Unavailable. Choose another digit.", "Занято. Выбери другую цифру.")
    }
    return tr("Works from any app", "Работает из других приложений")
  }
  var routes: some View {
    Box {
      Line(
        tr("Links via Finicky", "Ссылки через Finicky"),
        tr("Optional external browser rule", "Дополнительное правило для браузера")
      ) {
        Picker(
          "", selection: Binding(get: { p.browser }, set: { v in deck.edit(p) { $0.browser = v } })
        ) {
          ForEach(
            ["Google Chrome", "Firefox", "Safari", "Arc", "Brave Browser", "Microsoft Edge"],
            id: \.self
          ) { b in Text(b).tag(b) }
        }.labelsHidden().frame(width: 155).accessibilityLabel(tr("Browser", "Браузер"))
      }
      Divider()
      Line(
        tr(
          "Copy into the handlers array in ~/.finicky.js",
          "Вставь в массив handlers в ~/.finicky.js")
      ) {
        Button(copied ? tr("Copied", "Скопировано") : tr("Copy rule", "Копировать")) {
          let pb = NSPasteboard.general
          pb.clearContents()
          copied = pb.setString(deck.paths.finicky(p, source: deck.source), forType: .string)
          DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
        }
      }
    }
  }
}

struct GeneralView: View {
  @ObservedObject var deck: Deck
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(tr("Settings", "Настройки")).font(.system(size: 24, weight: .bold, design: .rounded))
          .padding(.top, 8)
        Box {
          Line(tr("Language", "Язык")) {
            Picker("", selection: Binding(get: { deck.language }, set: deck.setLanguage)) {
              Text(tr("System", "Системный")).tag("auto")
              Text("English").tag("en")
              Text("Русский").tag("ru")
            }.labelsHidden().frame(width: 150).accessibilityLabel(tr("Language", "Язык"))
          }
          Divider()
          Line(tr("Icon only in menu bar", "Только значок в строке меню")) {
            Toggle(
              "",
              isOn: Binding(
                get: { deck.settings.compact }, set: { v in deck.commit { $0.compact = v } })
            ).labelsHidden().toggleStyle(.switch)
          }
          Divider()
          Line(tr("Global shortcuts", "Глобальные сочетания клавиш")) {
            Toggle(
              "",
              isOn: Binding(
                get: { deck.settings.hotkeys }, set: { v in deck.commit { $0.hotkeys = v } })
            ).labelsHidden().toggleStyle(.switch)
          }
          Divider()
          Line(tr("Launch at login", "Запуск при входе в macOS")) {
            Toggle("", isOn: Binding(get: { deck.login }, set: deck.loginItem)).labelsHidden()
              .toggleStyle(.switch)
          }
        }
        Box {
          Line(tr("Original ChatGPT app", "Основной ChatGPT"), deck.source.path) {
            if deck.settings.appPath != nil {
              Button(tr("Reset", "Сброс")) { deck.commit { $0.appPath = nil } }
            }
            Button(tr("Choose…", "Выбрать…")) { deck.chooseSource() }
          }.disabled(!deck.opening.isEmpty)
          Divider()
          Line(tr("Local storage", "Локальное хранилище"), deck.paths.root.path) {
            Button("Finder") { NSWorkspace.shared.open(deck.paths.root) }
          }
        }
        if deck.settings.profiles.contains(where: { $0.archived }) {
          Text(tr("Archive", "Архив")).font(.headline)
          Box {
            ForEach(deck.settings.profiles.filter { $0.archived }) { p in
              Line(p.name) { Button(tr("Restore", "Вернуть")) { deck.restore(p) } }
            }
          }
        }
        Text(
          tr(
            "Sign in inside ChatGPT. Each extra profile keeps local data and a working copy of the app. Check the active account before sharing anything sensitive.",
            "Входи в аккаунт в самом ChatGPT. У дополнительных профилей отдельные данные и копия приложения. Проверяй аккаунт перед отправкой конфиденциальной информации."
          )
        )
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button(tr("Quit ProfileDeck", "Завершить ProfileDeck")) { deck.quit() }
      }.padding(30)
    }
  }
}
