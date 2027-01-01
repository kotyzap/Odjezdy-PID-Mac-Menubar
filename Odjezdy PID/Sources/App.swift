// Odjezdy PID - menu bar item and settings window. 4xs.dev
import AppKit
import Security
import ServiceManagement
import SwiftUI

// MARK: API key, kept in the macOS Keychain

enum KeyStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "dev.4xs.prague-departures",
        kSecAttrAccount as String: "golemio-api-key",
    ]
    static func load() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func save(_ key: String) -> Bool {
        let data = [kSecValueData as String: Data(key.utf8)]
        let s = SecItemUpdate(query as CFDictionary, data as CFDictionary)
        if s == errSecItemNotFound {
            return SecItemAdd(query.merging(data) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return s == errSecSuccess
    }
}

// MARK: State

@MainActor
final class Model: ObservableObject {
    @Published var key: String?
    @Published var choice: Choice? { didSet { saveChoice() } }
    @Published var walk: Int { didSet { UserDefaults.standard.set(walk, forKey: "walk"); onChange?() } }
    @Published var count: Int { didSet { UserDefaults.standard.set(count, forKey: "count"); onChange?() } }
    @Published var groups: [StopGroup] = []
    @Published var stopsError: String?
    @Published var loadingStops = false

    var departures: [Departure] = []
    var error: FetchError?
    var lastSuccess: Date?
    var onChange: (() -> Void)?

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["walk": 3, "count": 3])
        walk = d.integer(forKey: "walk")
        count = d.integer(forKey: "count")
        choice = d.data(forKey: "choice").flatMap { try? JSONDecoder().decode(Choice.self, from: $0) }
        key = KeyStore.load()
    }

    private func saveChoice() {
        UserDefaults.standard.set(try? JSONEncoder().encode(choice), forKey: "choice")
        onChange?()
    }

    /// With `only`, the platform's other lines start unticked.
    func pick(_ stop: StopGroup, _ d: Direction, only: String? = nil) {
        departures = []; lastSuccess = nil; error = nil
        choice = Choice(stop: stop.name, directionID: d.id, destinations: d.destinations,
                        gtfsIds: d.gtfsIds, lines: d.lines, type: d.type,
                        hidden: only == nil ? [] : d.lines.filter { $0 != only })
        Task { await refresh() }
    }

    func refresh() async {
        guard let key, let asked = choice?.gtfsIds else { return }
        do {
            let list = try await fetchDepartures(ids: asked, key: key)
            guard choice?.gtfsIds == asked else { return }   // another stop was picked meanwhile
            departures = list; lastSuccess = Date(); error = nil
        } catch {
            guard choice?.gtfsIds == asked else { return }
            self.error = error as? FetchError ?? .offline
        }
        onChange?()
    }

    /// Returns an error text, or nil when the key works and is saved.
    func tryKey(_ text: String) async -> String? {
        let k = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do { _ = try await fetchDepartures(ids: ["U749Z1P"], key: k) }
        catch FetchError.stopGone {}   // the key was accepted
        catch { return (error as? FetchError ?? .offline).text }
        guard KeyStore.save(k) else { return "The Keychain refused to save the key" }
        key = k
        await refresh()
        return nil
    }

    // The list changes daily, so a copy older than a day is downloaded again when Settings opens.
    private static let cache = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Odjezdy PID/stops.json")

    func loadStops() async {
        guard !loadingStops else { return }
        loadingStops = true; stopsError = nil
        defer { loadingStops = false }
        let file = Self.cache
        let age = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate.map { -$0.timeIntervalSinceNow }
        if groups.isEmpty, age != nil {
            groups = await Task.detached { (try? JSONDecoder().decode(StopList.self, from: Data(contentsOf: file)))?.served ?? [] }.value
        }
        if !groups.isEmpty, let age, age < 86_400 { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "https://data.pid.cz/stops/json/stops.json")!)
            groups = try await Task.detached {
                let list = try JSONDecoder().decode(StopList.self, from: data)
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(list).write(to: file, options: .atomic)
                return list.served
            }.value
        } catch {
            if groups.isEmpty { stopsError = "Couldn't download the PID stop list." }
        }
    }
}

// MARK: Settings window

/// The standard field border is nearly invisible on a white window, so this draws a clear one.
struct InputBox: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .focused($focused)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6)
                .strokeBorder(focused ? Color.accentColor : Color.primary.opacity(0.45), lineWidth: focused ? 2 : 1))
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    @State private var query = ""
    @State private var stop: StopGroup?
    @State private var keyText = ""
    @State private var keyError: String?
    @State private var checking = false
    @State private var changingKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            keySection
            Divider()
            stopSection
            Divider()
            options
            Text("Stops: [PID](https://pid.cz/en/opendata/), CC BY 4.0. Departures: [Golemio](https://golemio.cz). Made by [4xs.dev](https://www.4xs.dev), not an official PID app.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 460, height: 620, alignment: .top)
    }

    @ViewBuilder private var keySection: some View {
        if model.key != nil && !changingKey {
            HStack {
                Label("Golemio key saved", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Spacer()
                Button("Change key") { changingKey = true }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Golemio key").font(.headline)
                Text("Live departures need a free key. [Get one from Golemio](https://api.golemio.cz/api-keys/), then paste it here. It stays in this Mac's Keychain.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    SecureField("API key", text: $keyText).onSubmit(saveKey).modifier(InputBox())
                    Button("Save key", action: saveKey).disabled(keyText.isEmpty || checking)
                    if model.key != nil { Button("Cancel") { changingKey = false; keyError = nil } }
                }
                if let keyError { Text(keyError).foregroundStyle(.red) }
            }
        }
    }

    private func saveKey() {
        checking = true
        Task {
            keyError = await model.tryKey(keyText)
            checking = false
            if keyError == nil { keyText = ""; changingKey = false }
        }
    }

    @ViewBuilder private var stopSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Stop and direction").font(.headline)
            if let c = model.choice {
                Text("Showing \(c.stop) → \(c.destinations)").foregroundStyle(.secondary)
            }
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Stop name or line number, such as Tempo or 189", text: $query)
                    .onChange(of: query) { new in if new != stop?.name { stop = nil } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                }
            }
            .modifier(InputBox())
            if let e = model.stopsError {
                HStack { Text(e).foregroundStyle(.red); Button("Try again") { Task { await model.loadStops() } } }
            } else if model.groups.isEmpty {
                HStack { ProgressView().controlSize(.small); Text("Downloading the stop list…") }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if let stop { directionRows(stop) } else { stopRows }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private var stopRows: some View {
        let hits = search(query, in: model.groups)
        let lineHits = searchLine(query, in: model.groups)
        ForEach(lineHits) { h in
            row(selected: false, title: "\(icon(forType: h.type)) \(h.stop.name) → \(h.destination)",
                detail: ["Line \(h.line)", h.direction.platform.isEmpty ? nil : "Platform \(h.direction.platform)",
                         h.stop.municipality == "Praha" ? nil : h.stop.municipality].compactMap { $0 }.joined(separator: ", ")) {
                stop = h.stop
                query = h.stop.name
                model.pick(h.stop, h.direction, only: h.line)
            }
        }
        if !lineHits.isEmpty && !hits.isEmpty { Text("Stops").font(.headline).padding(.top, 8) }
        ForEach(hits, id: \.stops[0].id) { g in
            row(selected: false, title: g.name, detail: g.municipality == "Praha" ? "" : (g.municipality ?? "")) {
                stop = g
                query = g.name
            }
        }
        if hits.isEmpty && lineHits.isEmpty && !query.isEmpty && !model.groups.isEmpty {
            Text("No stop or line matches “\(query)”.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func directionRows(_ g: StopGroup) -> some View {
        ForEach(g.directions) { d in
            let on = model.choice?.stop == g.name && model.choice?.directionID == d.id
            row(selected: on, title: "\(icon(forType: d.type)) \(g.name) → \(d.destinations)",
                detail: (d.platform.isEmpty ? "" : "Platform \(d.platform): ") + d.lines.joined(separator: ", ")) {
                if !on { model.pick(g, d) }
            }
            if on && d.lines.count > 1 { lineToggles(d) }
        }
    }

    private func lineToggles(_ d: Direction) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), alignment: .leading)], alignment: .leading) {
            ForEach(d.lines, id: \.self) { line in
                Toggle(line, isOn: Binding(
                    get: { !(model.choice?.hidden.contains(line) ?? false) },
                    set: { show in
                        if show { model.choice?.hidden.removeAll { $0 == line } } else { model.choice?.hidden.append(line) }
                    }))
            }
        }
        .padding(.leading, 28).padding(.vertical, 4)
    }

    private func row(selected: Bool, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: selected ? "checkmark" : "chevron.right").frame(width: 16).foregroundStyle(.secondary)
                VStack(alignment: .leading) {
                    Text(title)
                    if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            Stepper("Hide departures sooner than \(model.walk) min", value: $model.walk, in: 0...30)
            Stepper("Show \(model.count) in the menu bar", value: $model.count, in: 1...3)
        }
    }
}

// MARK: Menu bar

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = Model()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        // Without an Edit menu, Cmd+V would not work in the key field.
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu(), editItem = NSMenuItem()
        main.addItem(NSMenuItem()); main.addItem(editItem)
        editItem.submenu = edit
        NSApp.mainMenu = main

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        model.onChange = { [weak self] in self?.showTitle() }
        showTitle()

        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in Task { @MainActor in await self?.tick() } }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
        Task { await tick() }
        if model.key == nil || model.choice == nil { openSettings() }
    }

    // Opening the app again shows Settings, also when the menu bar has no room for the item.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return true }

    private func tick() async {
        await model.refresh()
        showTitle()
    }

    private func showTitle() {
        item.button?.title = title
    }

    private var title: String {
        guard model.key != nil else { return "🚌 add key" }
        guard let c = model.choice else { return "🚌 choose stop" }
        // Short outages keep the last known times; after 10 minutes they can't be trusted.
        guard let t = model.lastSuccess, -t.timeIntervalSinceNow < 600 else {
            return "\(icon(forType: c.type)) " + (model.error == nil ? "…" : "?")
        }
        return menuBarTitle(upcoming(model.departures, choice: c, now: Date()), type: c.type,
                            walk: model.walk, count: model.count, now: Date())
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let c = model.choice {
            menu.addItem(.sectionTitle("\(c.stop) → \(c.destinations)"))
            if let e = model.error { menu.addItem(withTitle: "⚠️ \(e.text)", action: nil, keyEquivalent: "") }
            let now = Date()
            let list = upcoming(model.departures, choice: c, now: now).prefix(8)
            for d in list { menu.addItem(.departure(d, now)) }
            if list.isEmpty && model.error == nil && model.lastSuccess != nil {
                menu.addItem(withTitle: "Nothing in the next 6 hours", action: nil, keyEquivalent: "")
            }
            menu.addItem(.separator())
        }
        add(menu, "Refresh", #selector(refreshNow), "r")
        add(menu, "Settings…", #selector(openSettings), ",")
        add(menu, "Open at login", #selector(toggleLogin), "").state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Odjezdy PID", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func refreshNow() { Task { await tick() } }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }

    @objc func openSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Odjezdy PID"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Task { await model.loadStops() }
    }
}

extension NSMenuItem {
    static func sectionTitle(_ s: String) -> NSMenuItem {
        let i = NSMenuItem(title: s, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }
    static func departure(_ d: Departure, _ now: Date) -> NSMenuItem {
        let p = NSMutableParagraphStyle()
        p.tabStops = [50, 100, 160].map { NSTextTab(textAlignment: .left, location: $0) }
        let size = NSFont.menuFont(ofSize: 0).pointSize
        let i = NSMenuItem()
        i.attributedTitle = NSAttributedString(
            string: "\(clock.string(from: d.leaves))\t\(d.line)\t\(d.minutes(now)) min\t\(cleanDestination(d.trip.headsign)), \(d.status)",
            attributes: [.paragraphStyle: p, .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)])
        return i
    }
}
