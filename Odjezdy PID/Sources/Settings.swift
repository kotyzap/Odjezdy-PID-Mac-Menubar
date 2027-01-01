// Odjezdy PID - the panel under the menu bar, styled like odjezdypid.4xs.dev. 4xs.dev
import AppKit
import SwiftUI

// MARK: Colors and type

private func hex(_ v: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}

private func adaptive(_ light: Int, _ dark: Int) -> Color {
    Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? hex(dark) : hex(light) })
}

enum Style {
    static let metroA = adaptive(0x00985f, 0x15b377), metroB = adaptive(0xf5b21a, 0xffc53a), metroC = adaptive(0xd5213d, 0xf04058)
    static let sky = adaptive(0xdcebf8, 0x0c2138), paper = adaptive(0xffffff, 0x081523)
    static let ink = adaptive(0x10263c, 0xeaf2fa), soft = adaptive(0x47607a, 0xa3b8cc)
    static let accent = adaptive(0x0d5499, 0x2b7fe0), field = adaptive(0x7d93a8, 0x5c7690)

    static func sign(_ size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.condensed) }

    /// Colors that PID uses for each kind of transport, lighter in dark mode where they would disappear.
    static func line(_ name: String, _ type: String) -> Color {
        switch type {
        case "metro": return name == "A" ? metroA : name == "B" ? metroB : metroC
        case "tram": return adaptive(0x7a0603, 0xc8423e)
        case "train": return adaptive(0x251e62, 0x6f67c4)
        case "trolleybus": return adaptive(0x80166f, 0xb84aa6)
        case "ferry": return adaptive(0x00b3cb, 0x00b3cb)
        case "funicular": return adaptive(0xc9d022, 0xc9d022)
        default: return adaptive(0x007da8, 0x1c93bf)
        }
    }
    static func text(_ name: String, _ type: String) -> Color {
        type == "ferry" || type == "funicular" || (type == "metro" && name == "B") ? .black : .white
    }
}

// MARK: Parts

/// Three metro lines crossing the top of the panel.
struct MetroMap: View {
    var body: some View {
        Canvas { ctx, size in
            func line(_ color: Color, _ points: [(CGFloat, CGFloat)]) {
                var p = Path()
                p.addLines(points.map { CGPoint(x: size.width - $0.0, y: $0.1) })
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
            }
            func stop(_ x: CGFloat, _ y: CGFloat, change: Bool = false) {
                let r: CGFloat = change ? 7.5 : 2.5
                let dot = Path(ellipseIn: CGRect(x: size.width - x - r, y: y - r, width: 2 * r, height: 2 * r))
                ctx.fill(dot, with: .color(.white))
                if change { ctx.stroke(dot, with: .color(Color(nsColor: hex(0x10263c))), lineWidth: 2.5) }
            }
            line(Style.metroA, [(178, 122), (120, 64), (96, 64), (-10, -42)])
            line(Style.metroB, [(168, 90), (122, 90), (72, 40), (-10, 40)])
            line(Style.metroC, [(-10, 92), (50, 92), (158, -16)])
            for (x, y) in [(160, 104), (133, 77), (24, 40), (22, 92), (128, 14)] as [(CGFloat, CGFloat)] { stop(x, y) }
            stop(96, 64, change: true)
            stop(72, 40, change: true)
        }
        .accessibilityHidden(true)
    }
}

/// A line number in its PID color.
struct Badge: View {
    let name: String, type: String
    var on = true
    var body: some View {
        Text(name)
            .font(Style.sign(14)).lineLimit(1).minimumScaleFactor(0.6)
            .strikethrough(!on)
            .foregroundStyle(on ? Style.text(name, type) : Style.soft)
            .padding(.horizontal, 5)
            .frame(width: 44, height: 24)
            .background(on ? Style.line(name, type) : .clear, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(on ? .clear : Style.field))
    }
}

/// One stop on a vertical line. Rows without spacing between them join into one line.
struct Rail: View {
    let color: Color
    var up = true, down = true, filled = false, stop = true
    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle().fill(up ? color : .clear).frame(height: 12)
                Rectangle().fill(down ? color : .clear)
            }
            .frame(width: 7)
            if stop {
                Circle().fill(filled ? color : Style.paper)
                    .overlay(Circle().strokeBorder(color, lineWidth: 3.5))
                    .frame(width: 16, height: 16).padding(.top, 4)
            }
        }
        .frame(width: 18)
        .accessibilityHidden(true)
    }
}

/// The standard field border is nearly invisible on a white window, so this draws a clear one.
struct InputBox: ViewModifier {
    @FocusState private var focused: Bool
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .focused($focused)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Style.paper, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(focused ? Style.accent : Style.field, lineWidth: focused ? 2 : 1))
    }
}

// MARK: Panel

private struct ContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct PanelView: View {
    private static let header: CGFloat = 92, footer: CGFloat = 46
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    @ObservedObject var model: Model
    let close: () -> Void
    let resize: (CGFloat) -> Void
    @State private var contentHeight: CGFloat = 0
    @State private var query = ""
    @State private var stop: StopGroup?
    @State private var keyText = ""
    @State private var keyError: String?
    @State private var checking = false

    private var settingsShown: Bool { model.settingsOpen || model.watches.isEmpty }
    private var searching: Bool { settingsShown && !model.keyPage && !query.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Text("Odjezdy PID Menubar").font(Style.sign(30))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.horizontal, 20).padding(.bottom, 12)
                .frame(height: Self.header)
                .background(MetroMap())
                .background(Style.sky)
            ScrollViewReader { scroll in
                ScrollView {
                    content.padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GeometryReader { Color.clear.preference(key: ContentHeight.self, value: $0.size.height) })
                }
                .onPreferenceChange(ContentHeight.self) { contentHeight = $0 }
                .onChange(of: model.settingsOpen) { open in
                    // Only moves when the screen is too low for everything.
                    if open { DispatchQueue.main.async { scroll.scrollTo("settings", anchor: .top) } }
                }
            }
            footer
        }
        // Search results change with each letter, so the panel keeps one height while they show.
        .onChange(of: searching ? 540 : contentHeight) { if $0 > 0 { resize(Self.header + $0 + Self.footer) } }
        .foregroundStyle(Style.ink)
        .tint(Style.accent)
        .background(Style.paper)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Style.field.opacity(0.4)))
    }

    @ViewBuilder private var content: some View {
        if model.keyPage { keyPage } else {
            VStack(alignment: .leading, spacing: 16) {
                if model.keyRefused { refusedBanner } else if model.key == nil { trialBanner }
                if !searching && !model.watches.isEmpty { departures }
                if settingsShown {
                    if !searching && !model.watches.isEmpty { Divider().id("settings") }
                    if !model.watches.isEmpty { stopTabs }
                    if !searching, let c = model.choice { current(c) }
                    searchSection
                    if !searching {
                        Divider()
                        options
                        if model.key != nil {
                            HStack {
                                Label("Golemio key saved", systemImage: "checkmark.circle.fill").foregroundStyle(Style.metroA)
                                Spacer()
                                Button("Change key") { model.keyPage = true }
                            }
                        }
                        Text("Version \(version). Made by [4xs.dev](https://www.4xs.dev), not an official PID app.\nStops: [PID](https://pid.cz/en/opendata/), CC BY 4.0. Departures: [Golemio](https://golemio.cz).")
                            .font(.caption).foregroundStyle(Style.soft)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 20) {
            command("Refresh", "arrow.clockwise", "r") { Task { await model.refresh() } }
            command("Settings", settingsShown && !model.keyPage ? "chevron.up" : "gearshape", ",") {
                model.settingsOpen = model.keyPage || !model.settingsOpen
                model.keyPage = false
                query = ""
            }
            Spacer()
            command("Quit", "power", "q") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 20)
        .frame(height: Self.footer)
        .background(Style.sky)
    }

    private func command(_ title: String, _ symbol: String, _ key: Character, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).frame(width: 16)
                Text(title).fontWeight(.medium)
                Text("⌘\(String(key).uppercased())").font(.caption).foregroundStyle(Style.soft)
            }
            .foregroundStyle(Style.accent)
            .frame(maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(key))
        .accessibilityLabel(title)
    }

    // MARK: Departures

    private var departures: some View {
        TimelineView(.periodic(from: .now, by: 10)) { t in
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(model.watches.enumerated()), id: \.offset) { _, w in board(w.choice, t.date) }
            }
        }
    }

    /// Fewer rows with two stops, and with settings open, so that everything fits on most screens.
    private var rows: Int {
        let two = model.watches.count > 1
        return settingsShown ? (two ? 3 : 5) : (two ? 5 : 8)
    }

    private func board(_ c: Choice, _ now: Date) -> some View {
        let live = model.live[c.directionID] ?? Model.Live()
        let list = upcoming(live.departures, choice: c, now: now).prefix(rows)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(c.stop).font(Style.sign(20)).lineLimit(1).layoutPriority(1)
                Text("→ \(c.destinations)").font(Style.sign(15)).foregroundStyle(Style.soft).lineLimit(1).help(c.destinations)
            }
            if let e = live.error { Text("⚠️ \(e.text)").foregroundStyle(Style.metroC) }
            ForEach(Array(list.enumerated()), id: \.offset) { _, d in departure(d, c, now) }
            if list.isEmpty && live.error == nil && (model.key != nil || model.onTrial) {
                Text(live.lastSuccess == nil ? "Loading departures…" : "Nothing in the next 6 hours").foregroundStyle(Style.soft)
            }
        }
    }

    private func departure(_ d: Departure, _ c: Choice, _ now: Date) -> some View {
        let to = cleanDestination(d.trip.headsign), late = d.delay.is_available && (d.delay.minutes ?? 0) > 0
        return HStack(spacing: 8) {
            Text(d.icon).font(.title3).frame(width: 24)
            Badge(name: d.line, type: d.type)
            Text(to).lineLimit(1).help(to)
            Spacer(minLength: 0)
            Text(d.status).font(.caption).lineLimit(1).fixedSize()
                .foregroundStyle(late ? Style.metroC : d.delay.is_available ? Style.metroA : Style.soft)
            Text(clock.string(from: d.leaves)).monospacedDigit().foregroundStyle(Style.soft).frame(width: 42, alignment: .trailing)
            Text("\(d.minutes(now)) min").font(Style.sign(17)).monospacedDigit().lineLimit(1).frame(width: 62, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Key

    /// macOS can ask about the saved key after an update. This shows when the answer was no.
    private var refusedBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your saved key is locked").font(Style.sign(18))
                Text("macOS didn't let the app read it. Try again and choose “Always Allow”.").font(.caption)
            }
            HStack(spacing: 12) {
                Button("Try again") { model.reloadKey() }.buttonStyle(.borderedProminent)
                Button("Use another key") { model.keyPage = true }
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Style.sky, in: RoundedRectangle(cornerRadius: 10))
    }

    /// Counts the trial down, then says why a key is needed.
    private var trialBanner: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let left = Int(Trial.left(since: model.trialStart).rounded(.up))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(left > 0 ? "Live trial: \(left / 60):\(String(format: "%02d", left % 60)) left" : "Your trial has ended")
                        .font(Style.sign(18)).monospacedDigit()
                    Text(left > 0 ? "After that, the app needs your own free key." : "A free key brings your departures back.")
                        .font(.caption)
                }
                Spacer()
                Button("Get a free key") { model.keyPage = true }.buttonStyle(.borderedProminent).controlSize(.large)
            }
            .padding(14)
            .background(Style.sky, in: RoundedRectangle(cornerRadius: 10))
        }
    }

    /// The steps drawn as stops on a line, as on the website.
    private var keyPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { model.keyPage = false; keyError = nil } label: { Label("Back to departures", systemImage: "chevron.left") }
                .buttonStyle(.plain).foregroundStyle(Style.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) {
                    Button(action: close) { Image(systemName: "xmark").padding(4).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Style.soft).help("Close").accessibilityLabel("Close")
                }
            Text(model.key == nil ? "Get your free Golemio key" : "Change your Golemio key").font(Style.sign(24)).padding(.top, 14)
            if let c = model.watches.first?.choice, model.key == nil, !model.keyRefused, !model.onTrial {
                Text("Your 5-minute trial has ended. Add a free key to keep \(c.stop) in your menu bar.")
                    .fontWeight(.medium).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            Text("Golemio is Prague's data platform. It tells the app when your tram or bus really leaves, and gives everyone a free key.")
                .foregroundStyle(Style.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 20)
            step(1, "Sign up", "[Open Golemio](https://api.golemio.cz/api-keys/auth/sign-up) and register with your email and a password.")
            step(2, "Confirm your email", "Golemio sends you a message. Click the link in it.")
            step(3, "Create a key", "[Sign in](https://api.golemio.cz/api-keys/), create a new API key and copy all of it. It's long.")
            step(4, "Paste it here", "It stays in this Mac's Keychain. Don't share it with anyone.", last: true)
            HStack {
                SecureField("API key", text: $keyText).onSubmit(saveKey).modifier(InputBox())
                Button("Save key", action: saveKey).buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(keyText.isEmpty || checking)
            }
            .padding(.leading, 28)
            if let keyError { Text(keyError).foregroundStyle(Style.metroC).padding(.leading, 28).padding(.top, 8) }
            Spacer(minLength: 0)
        }
    }

    private func step(_ n: Int, _ title: String, _ text: LocalizedStringKey, last: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Rail(color: Style.metroC, up: n > 1, down: !last, filled: last)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(n). \(title)").font(Style.sign(18))
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, last ? 10 : 20)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func saveKey() {
        checking = true
        Task {
            keyError = await model.tryKey(keyText)
            checking = false
            if keyError == nil { keyText = "" }
        }
    }

    // MARK: Stops to watch

    private var stopTabs: some View {
        HStack(spacing: 8) {
            ForEach(Array(model.watches.enumerated()), id: \.offset) { i, w in tab(i, Text("\(i + 1). \(w.choice.stop)")) }
            if model.watches.count < Watch.limit {
                tab(model.watches.count, Text("\(Image(systemName: "plus")) Add a second stop"))
            }
            Spacer(minLength: 0)
            if model.watches.count > 1 {
                Button("Remove") { model.removeStop(); query = "" }
                    .help("Stop watching \(model.choice?.stop ?? "")")
            }
        }
    }

    private func tab(_ i: Int, _ label: Text) -> some View {
        let on = model.tab == i
        return Button { model.tab = i; query = "" } label: {
            label.fontWeight(.medium).lineLimit(1)
                .foregroundStyle(on ? .white : Style.accent)
                .padding(.horizontal, 12).frame(height: 28)
                .background(on ? Style.accent : Style.sky, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: The chosen direction

    private func current(_ c: Choice) -> some View {
        let color = Style.line(c.lines.first ?? "", c.type)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: 10) {
                        Rail(color: color, up: false)
                        Text(c.stop).font(Style.sign(20)).padding(.bottom, 8)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        Rail(color: color, down: false, filled: true)
                        Text(c.destinations).font(Style.sign(16)).foregroundStyle(Style.soft).padding(.top, 2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(icon(forType: c.type)).font(.system(size: 42)).accessibilityHidden(true)
            }
            if c.lines.count > 1 {
                badges(c.lines) { line in
                    let on = !c.hidden.contains(line)
                    Button { model.toggle(line: line) } label: { Badge(name: line, type: c.lineTypes?[line] ?? c.type, on: on) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Line \(line)").accessibilityValue(on ? "shown" : "hidden")
                        .help(on ? "Hide line \(line)" : "Show line \(line)")
                }
                Text("Click a line to hide or show it.").font(.caption).foregroundStyle(Style.soft)
            }
        }
    }

    private func badges<V: View>(_ lines: [String], @ViewBuilder _ one: @escaping (String) -> V) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 44), spacing: 5)], alignment: .leading, spacing: 5) {
            ForEach(lines, id: \.self, content: one)
        }
    }

    // MARK: Search

    private var searchTitle: String {
        if model.choice == nil { return model.watches.isEmpty ? "Choose your stop" : "Choose the second stop" }
        return model.start != nil && model.tab == 0 ? "Choose your stop" : "Choose another stop"
    }

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(searchTitle).font(Style.sign(20))
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Style.soft)
                TextField("Stop name or line number, such as Anděl or 22", text: $query)
                    .onChange(of: query) { new in if new != stop?.name { stop = nil } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(Style.soft).accessibilityLabel("Clear search")
                }
            }
            .modifier(InputBox())
            if let e = model.stopsError {
                HStack { Text(e).foregroundStyle(Style.metroC); Button("Try again") { Task { await model.loadStops() } } }
            } else if model.groups.isEmpty {
                HStack { ProgressView().controlSize(.small); Text("Downloading the stop list…") }
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                if let stop { directionRows(stop) }
                else if query.isEmpty { suggestion }
                else { results }
            }
        }
    }

    @ViewBuilder private var suggestion: some View {
        if let start = model.start, let g = start.stop(in: model.groups), model.choice?.stop == g.name {
            HStack {
                Text(g.name).font(Style.sign(16))
                Text(start.guess ? "A station near you, to start with" : "A station to start with").font(.caption).foregroundStyle(Style.soft)
            }
            .padding(.top, 4)
            directionRows(g)
        }
    }

    @ViewBuilder private var results: some View {
        let stops = search(query, in: model.groups)
        let hits = searchLine(query, in: model.groups)
        // A few numbers, such as P2, are both a train and a ferry.
        ForEach(Array(Set(hits.map(\.type))).sorted(), id: \.self) { type in
            lineRows(hits.filter { $0.type == type })
        }
        if !hits.isEmpty && !stops.isEmpty { Text("Stops").font(Style.sign(16)).padding(.top, 12).padding(.bottom, 4) }
        ForEach(stops, id: \.stops[0].id) { g in
            Button { stop = g; query = g.name } label: {
                HStack(spacing: 8) {
                    Text(g.name).fontWeight(.medium)
                    Text(g.types.map(icon(forType:)).joined())
                    Spacer()
                    Text(place(g)).font(.caption).foregroundStyle(Style.soft)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Style.soft)
                }
                .padding(.vertical, 6).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        if stops.isEmpty && hits.isEmpty && !query.isEmpty && !model.groups.isEmpty {
            Text("No stop or line matches “\(query)”.").foregroundStyle(Style.soft)
        }
    }

    private func place(_ g: StopGroup) -> String { g.municipality == "Praha" ? "" : g.municipality ?? "" }

    /// The line drawn as on a metro map, with the directions you can take from each stop.
    @ViewBuilder private func lineRows(_ hits: [LineHit]) -> some View {
        if let first = hits.first {
            HStack {
                Text(icon(forType: first.type)).font(.title2)
                Badge(name: first.line, type: first.type)
                Text("Stops from A to Z").font(.caption).foregroundStyle(Style.soft)
            }
            .padding(.top, 4).padding(.bottom, 8)
        }
        ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
            let newStop = i == 0 || hits[i - 1].stop.stops[0].id != h.stop.stops[0].id
            let on = model.choice?.directionID == h.direction.id
            Button { model.pick(h.stop, h.direction, only: h.line); query = "" } label: {
                HStack(alignment: .top, spacing: 10) {
                    Rail(color: Style.line(h.line, h.type), up: i > 0, down: i < hits.count - 1, filled: on, stop: newStop)
                    VStack(alignment: .leading, spacing: 2) {
                        if newStop {
                            HStack { Text(h.stop.name).fontWeight(.medium); Spacer(); Text(place(h.stop)).font(.caption).foregroundStyle(Style.soft) }
                        }
                        HStack { Text("→ \(h.destination)").foregroundStyle(Style.accent); if on { Image(systemName: "checkmark").foregroundStyle(Style.metroA) } }
                    }
                    .padding(.top, newStop ? 4 : 0).padding(.bottom, 5)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(h.stop.name) to \(h.destination)")
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    private func directionRows(_ g: StopGroup) -> some View {
        ForEach(g.directions) { d in
            let on = model.choice?.directionID == d.id
            Button { model.pick(g, d); query = "" } label: {
                HStack(alignment: .top, spacing: 10) {
                    Text(icon(forType: d.type)).font(.title2)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("→ \(d.destinations)").fontWeight(.medium)
                            Spacer()
                            if on { Image(systemName: "checkmark").foregroundStyle(Style.metroA) }
                            if !d.platform.isEmpty { Text("Platform \(d.platform)").font(.caption).foregroundStyle(Style.soft) }
                        }
                        badges(d.lines) { Badge(name: $0, type: d.types[$0] ?? d.type) }
                    }
                }
                .padding(.vertical, 9).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(g.name) to \(d.destinations), lines \(d.lines.joined(separator: ", "))")
            .accessibilityAddTraits(on ? .isSelected : [])
            Divider()
        }
    }

    // MARK: Options

    private var options: some View {
        VStack(spacing: 12) {
            row("clock", Style.metroA, "Show departures as",
                model.display == .minutes ? "22 - 8 min" : model.display == .time ? "22 - 15:53, delays included" : "Switches every 5 seconds") {
                Picker("Show departures as", selection: $model.display) {
                    ForEach(Display.allCases, id: \.self) { Text($0.name) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if model.watches.indices.contains(model.tab) {
                let w = model.watches[model.tab], two = model.watches.count > 1
                option("figure.walk", Style.accent, "Hide departures sooner than",
                       two ? "At \(w.choice.stop), so you can still catch them" : "So you only see the ones you can catch",
                       value: "\(w.walk) min", setting(\.walk), 0...30)
                option("menubar.rectangle", Style.metroC, "Departures in the menu bar",
                       two ? "From \(w.choice.stop)" : "Show fewer if your menu bar is full",
                       value: "\(w.count)", setting(\.count), 1...3)
                if two {
                    row("textformat", Style.metroB, "Stop names in the menu bar", model.showNames ? "Hide them to save space" : "The first stop is on the left") {
                        Toggle("Stop names in the menu bar", isOn: $model.showNames).toggleStyle(.switch).labelsHidden()
                    }
                }
            }
            row("power", Style.soft, "Open at login", "So your departures are there after a restart") {
                Toggle("Open at login", isOn: Binding(get: { model.openAtLogin }, set: { _ in model.toggleLogin() })).toggleStyle(.switch).labelsHidden()
            }
        }
    }

    private func setting(_ path: WritableKeyPath<Watch, Int>) -> Binding<Int> {
        Binding(get: { model.watches.indices.contains(model.tab) ? model.watches[model.tab][keyPath: path] : 0 },
                set: { if model.watches.indices.contains(model.tab) { model.watches[model.tab][keyPath: path] = $0 } })
    }

    private func option(_ symbol: String, _ color: Color, _ title: String, _ detail: String,
                        value: String, _ number: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        row(symbol, color, title, detail) {
            Text(value).font(Style.sign(18))
            Stepper(title, value: number, in: range).labelsHidden().accessibilityValue(value)
        }
    }

    private func row<V: View>(_ symbol: String, _ color: Color, _ title: String, _ detail: String,
                              @ViewBuilder control: () -> V) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.caption).foregroundStyle(Style.soft)
            }
            Spacer()
            control()
        }
    }
}
