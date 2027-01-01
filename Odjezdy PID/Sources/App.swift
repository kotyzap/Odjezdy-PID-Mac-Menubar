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
    @Published var watches: [Watch] { didSet { Watch.save(watches, .standard); onChange?() } }
    /// The stop that Settings shows. Equal to watches.count while a stop is being added.
    @Published var tab = 0
    var choice: Choice? { watches.indices.contains(tab) ? watches[tab].choice : nil }
    @Published var display: Display { didSet { UserDefaults.standard.set(display.rawValue, forKey: "display"); onChange?() } }
    /// Only matters with two stops. One stop never shows its name.
    @Published var showNames: Bool { didSet { UserDefaults.standard.set(showNames, forKey: "showNames"); onChange?() } }
    @Published var groups: [StopGroup] = []
    @Published var stopsError: String?
    @Published var start: Start?
    @Published var keyPage = false
    @Published var trialStart: Date? { didSet { UserDefaults.standard.set(trialStart, forKey: "trialStart") } }
    var onTrial: Bool { key == nil && Trial.left(since: trialStart) > 0 }
    @Published var loadingStops = false

    struct Live {
        var departures: [Departure] = []
        var error: FetchError?
        var lastSuccess: Date?
    }
    var live: [String: Live] = [:]   // by direction
    var onChange: (() -> Void)?

    init() {
        let d = UserDefaults.standard
        display = d.string(forKey: "display").flatMap(Display.init) ?? .minutes
        showNames = d.object(forKey: "showNames") as? Bool ?? true
        watches = Watch.load(d)
        trialStart = d.object(forKey: "trialStart") as? Date
        key = KeyStore.load()
        keyPage = key == nil && !onTrial
    }

    /// With `only`, the platform's other lines start unticked.
    func pick(_ stop: StopGroup, _ d: Direction, only: String? = nil) {
        let c = Choice(stop: stop.name, directionID: d.id, destinations: d.destinations,
                        gtfsIds: d.gtfsIds, lines: d.lines, type: d.type, lineTypes: d.types,
                        hidden: only == nil ? [] : d.lines.filter { $0 != only })
        if watches.indices.contains(tab) {
            watches[tab].choice = c
        } else if watches.isEmpty {
            watches = [Watch(choice: c)]
        } else {
            // Two from the first stop and one from the second still fit in most menu bars.
            var first = watches[0]
            first.count = min(first.count, 2)
            watches = [first, Watch(choice: c, walk: first.walk, count: 1)]
        }
        Task { await refresh(c) }
    }

    func removeStop() {
        guard watches.count > 1, watches.indices.contains(tab) else { return }
        watches.remove(at: tab)
        tab = 0
    }

    func refresh() async {
        for w in watches { await refresh(w.choice) }
    }

    private func refresh(_ c: Choice) async {
        guard key != nil || onTrial else { return }
        do {
            let list = if let key { try await fetchDepartures(ids: c.gtfsIds, key: key) } else { try await Trial.fetch(ids: c.gtfsIds) }
            live[c.directionID] = Live(departures: list, lastSuccess: Date())
            if key == nil && trialStart == nil { trialStart = Date() }
        } catch {
            live[c.directionID, default: Live()].error = error as? FetchError ?? .offline
            if key == nil && trialStart == nil { keyPage = true }   // no trial to show, so explain the key
        }
        onChange?()
    }

    /// Starts with a station near the person, so that the first thing they see is live departures.
    func suggestStart() async {
        guard watches.isEmpty, start == nil else { return }
        let s = await Start.fetch()
        guard watches.isEmpty, let g = s.stop(in: groups), let d = g.directions.first else { return }
        start = s
        pick(g, d)
    }

    func endTrial() {
        live = [:]
        keyPage = true
        onChange?()
    }

    /// Returns an error text, or nil when the key works and is saved.
    func tryKey(_ text: String) async -> String? {
        let k = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do { _ = try await fetchDepartures(ids: ["U360Z1P"], key: k) }
        catch FetchError.stopGone {}   // the key was accepted
        catch { return (error as? FetchError ?? .offline).text }
        guard KeyStore.save(k) else { return "The Keychain refused to save the key" }
        key = k
        keyPage = false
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

// MARK: Menu bar

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let model = Model()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var window: NSWindow?
    private var switching: Timer?
    private var showTime = false
    private var trialEnd: Timer?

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
        model.onChange = { [weak self] in self?.update() }
        update()

        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in Task { @MainActor in await self?.tick() } }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
        Task { await tick() }
        if model.key == nil || model.watches.isEmpty {
            // The item needs a moment to get its place in the menu bar.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.openSettings() }
        }
    }

    // Opening the app again shows Settings, also when the menu bar has no room for the item.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { openSettings(); return true }

    private func tick() async {
        await model.refresh()
        showTitle()
    }

    private func showTitle() {
        item.button?.attributedTitle = title
    }

    private func update() {
        if model.display != .both {
            switching?.invalidate(); switching = nil
            showTime = model.display == .time
        } else if switching == nil {
            let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.showTime.toggle(); self?.showTitle() }
            }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            switching = t
        }
        if model.key == nil, model.trialStart != nil, model.onTrial, trialEnd == nil {
            let t = Timer(timeInterval: Trial.left(since: model.trialStart), repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.model.key == nil else { return }
                    self.model.endTrial()
                    self.openSettings()
                }
            }
            RunLoop.main.add(t, forMode: .common)
            trialEnd = t
        }
        showTitle()
    }

    private var title: NSAttributedString {
        func plain(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: NSFont.menuBarFont(ofSize: 0)]) }
        let failed = model.live.values.contains { $0.error != nil }
        if model.key == nil && (!model.onTrial || (model.trialStart == nil && failed)) { return plain("🚌 add key") }
        if model.watches.isEmpty { return plain("🚌 choose stop") }
        let out = NSMutableAttributedString()
        for (i, w) in model.watches.enumerated() {
            if i > 0 { out.append(plain("  │  ")) }
            if model.watches.count > 1 && model.showNames { out.append(plain("\(shortName(w.choice.stop)) ")) }
            out.append(departures(of: w, plain))
        }
        return out
    }

    private func departures(of w: Watch, _ plain: (String) -> NSAttributedString) -> NSAttributedString {
        let live = model.live[w.choice.directionID] ?? Model.Live(), symbol = icon(forType: w.choice.type), now = Date()
        // Short outages keep the last known times; after 10 minutes they can't be trusted.
        guard let t = live.lastSuccess, now.timeIntervalSince(t) < 600 else { return plain("\(symbol) " + (live.error == nil ? "…" : "?")) }
        let texts = menuBarTexts(upcoming(live.departures, choice: w.choice, now: now), walk: w.walk, count: w.count, now: now)
        if texts.isEmpty { return plain("\(symbol) –") }
        let out = NSMutableAttributedString()
        for (i, t) in texts.enumerated() {
            if i > 0 { out.append(plain("    ")) }
            let shown = NSMutableAttributedString(attributedString: plain(showTime ? t.time : t.minutes))
            if model.display == .both {
                // Widen the shorter text to the longer one, so that nothing moves when they switch.
                let gap = max(plain(t.time).size().width, plain(t.minutes).size().width) - shown.size().width
                shown.addAttribute(.kern, value: gap, range: NSRange(location: shown.length - 1, length: 1))
            }
            out.append(shown)
        }
        return out
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for w in model.watches {
            let c = w.choice, live = model.live[c.directionID] ?? Model.Live()
            menu.addItem(.sectionTitle("\(c.stop) → \(c.destinations)"))
            if let e = live.error { menu.addItem(withTitle: "⚠️ \(e.text)", action: nil, keyEquivalent: "") }
            let now = Date()
            let list = upcoming(live.departures, choice: c, now: now).prefix(model.watches.count > 1 ? 5 : 8)
            for d in list { menu.addItem(.departure(d, now)) }
            if list.isEmpty && live.error == nil && live.lastSuccess != nil {
                menu.addItem(withTitle: "Nothing in the next 6 hours", action: nil, keyEquivalent: "")
            }
            menu.addItem(.separator())
        }
        if model.key == nil {
            let left = Int((Trial.left(since: model.trialStart) / 60).rounded(.up))
            add(menu, left > 0 ? "Trial: \(left) min left. Get a free key…" : "Get a free key…", #selector(openKeyPage), "")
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

    @objc private func openKeyPage() {
        model.keyPage = true
        openSettings()
    }

    @objc func openSettings() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Odjezdy PID"
            w.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            window = w
        }
        if let window, !window.isVisible {
            model.tab = 0
            place(window)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        Task {
            await model.loadStops()
            await model.suggestStart()
        }
    }

    /// Right below the menu bar item, or in the top right corner when the menu bar has no room for the item.
    private func place(_ w: NSWindow) {
        let item = item.button?.window?.frame ?? .zero
        let onItem = NSScreen.screens.first { $0.frame.intersects(item) && item.minY >= $0.visibleFrame.maxY - 2 }
        guard let area = (onItem ?? NSScreen.main)?.visibleFrame else { return }
        let size = NSSize(width: 480, height: min(844, area.height - 16))
        let x = onItem == nil ? area.maxX : item.midX - size.width / 2
        w.setFrame(NSRect(x: min(max(x, area.minX + 8), area.maxX - size.width - 8), y: area.maxY - size.height - 6,
                          width: size.width, height: size.height), display: true)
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
        p.tabStops = [50, 74, 124, 184].map { NSTextTab(textAlignment: .left, location: $0) }
        let size = NSFont.menuFont(ofSize: 0).pointSize
        let i = NSMenuItem()
        i.attributedTitle = NSAttributedString(
            string: "\(clock.string(from: d.leaves))\t\(d.icon)\t\(d.line)\t\(d.minutes(now)) min\t\(cleanDestination(d.trip.headsign)), \(d.status)",
            attributes: [.paragraphStyle: p, .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)])
        return i
    }
}
