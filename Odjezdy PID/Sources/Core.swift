// Odjezdy PID - data and logic, no UI. 4xs.dev
import Foundation

// MARK: PID stop list (https://data.pid.cz/stops/json/stops.json)

struct StopList: Codable {
    let stopGroups: [StopGroup]
    /// Without stops that no line uses at the moment.
    var served: [StopGroup] {
        stopGroups.filter { g in g.stops.contains { !$0.lines.isEmpty } }.map { g in
            var g = g
            g.name = g.name.replacingOccurrences(of: "  ", with: " ")   // "Újezd  LD"
            return g
        }
    }
}

struct StopGroup: Codable {
    var name: String
    let municipality: String?
    let node: Int
    let stops: [Platform]
}

struct Platform: Codable {
    let id: String
    let platform: String?
    let gtfsIds: [String]
    let lines: [Line]
}

struct Line: Codable {
    let name: String
    let type: String
    let direction: String
    let isNight: Bool?
}

/// One thing the person can pick: a platform, labelled by where its lines go.
struct Direction: Identifiable, Hashable {
    let id: String
    let platform: String
    let gtfsIds: [String]
    let destinations: String
    let lines: [String]
    let type: String
    let types: [String: String]   // by line
}

func cleanDestination(_ s: String) -> String {
    let s = s.hasPrefix("Praha,") ? String(s.dropFirst("Praha,".count)) : s
    return s.replacingOccurrences(of: ",", with: ", ")
}

extension StopGroup {
    /// Kinds of transport that stop here, rail first.
    var types: [String] {
        let here = Set(stops.flatMap { $0.lines.map(\.type) })
        return ["metro", "tram", "train", "bus", "trolleybus", "ferry", "funicular"].filter(here.contains)
    }

    /// The funicular's stops are named "Petřín LD", but its destination is just "Petřín".
    func isHere(_ destination: String) -> Bool { destination == name || destination + " LD" == name }

    var directions: [Direction] {
        let all = stops.compactMap { direction($0, $0.lines) }
        // Lines that end here only drop people off, so they are not a direction to travel in.
        let leaving = stops.compactMap { s in
            direction(s, s.lines.filter { !isHere(cleanDestination($0.direction)) })
        }
        return (leaving.isEmpty ? all : leaving)
            .sorted { $0.platform.localizedStandardCompare($1.platform) == .orderedAscending }
    }

    /// Where the lines that are switched on go. Nil when none are, or when the platform is gone.
    func destinations(for c: Choice) -> String? {
        guard let s = stops.first(where: { $0.id == c.directionID }) else { return nil }
        let on = s.lines.filter { !c.hidden.contains($0.name) && !isHere(cleanDestination($0.direction)) }
        return on.isEmpty ? nil : label(s, on)
    }

    /// The same choice with the lines and ids that the platform has now. They can change after it was saved.
    func updated(_ c: Choice) -> Choice {
        guard let d = directions.first(where: { $0.id == c.directionID }) else { return c }
        var c = c
        c.gtfsIds = d.gtfsIds; c.lines = d.lines; c.type = d.type; c.lineTypes = d.types
        c.destinations = destinations(for: c) ?? c.destinations
        return c
    }

    private func label(_ stop: Platform, _ lines: [Line]) -> String {
        // Name the daytime destinations; most lines first, otherwise in timetable order.
        let day = lines.filter { $0.isNight != true }
        var order: [String] = [], count: [String: Int] = [:]
        for d in (day.isEmpty ? lines : day).map({ cleanDestination($0.direction) }) {
            if count[d] == nil { order.append(d) }
            count[d, default: 0] += 1
        }
        let ranked = order.enumerated()
            .sorted { (count[$0.element]!, $1.offset) > (count[$1.element]!, $0.offset) }
            .map(\.element)
        // PID lists train stations as one stop without platforms, so there is no direction to choose.
        return stop.platform == nil && lines[0].type == "train" ? "all trains" : ranked.prefix(3).joined(separator: " / ") + (ranked.count > 3 ? " …" : "")
    }

    private func direction(_ stop: Platform, _ lines: [Line]) -> Direction? {
        guard !lines.isEmpty, !stop.gtfsIds.isEmpty else { return nil }
        var names: [String] = []
        for l in lines where !names.contains(l.name) { names.append(l.name) }
        return Direction(id: stop.id, platform: stop.platform ?? "", gtfsIds: stop.gtfsIds,
                         destinations: label(stop, lines), lines: names, type: lines[0].type,
                         types: Dictionary(lines.map { ($0.name, $0.type) }) { a, _ in a })
    }
}

func fold(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "cs_CZ"))
}

/// Every typed word must start a word of the stop name. Names starting with the query come first, then busier stops.
func search(_ query: String, in groups: [StopGroup], limit: Int = 60) -> [StopGroup] {
    let q = fold(query).trimmingCharacters(in: .whitespaces)
    let words = q.split(separator: " ")
    guard !words.isEmpty else { return [] }
    let hits = groups.compactMap { g -> (StopGroup, Bool, Int)? in
        let name = fold(g.name)
        let parts = name.split { !$0.isLetter && !$0.isNumber }
        guard words.allSatisfy({ w in parts.contains { $0.hasPrefix(w) } }) else { return nil }
        return (g, name.hasPrefix(q), g.stops.reduce(0) { $0 + $1.lines.count })
    }
    return hits.sorted { ($0.1 ? 1 : 0, $0.2) > ($1.1 ? 1 : 0, $1.2) }.prefix(limit).map(\.0)
}

/// A stop and direction where one line leaves.
struct LineHit: Identifiable {
    let stop: StopGroup
    let direction: Direction
    let line: String
    let destination: String
    let type: String
    var id: String { "\(direction.id) \(type)" }
}

/// Finds the line that the query starts with, such as "22", "s9" or "22 malo". Words after it filter the stops.
func searchLine(_ query: String, in groups: [StopGroup]) -> [LineHit] {
    let q = fold(query).trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return [] }
    var hits: [LineHit] = []
    for g in groups {
        for s in g.stops {
            let lines = s.lines.filter { let n = fold($0.name); return q == n || q.hasPrefix(n + " ") }
            guard let first = lines.first else { continue }
            let rest = q.dropFirst(fold(first.name).count).trimmingCharacters(in: .whitespaces)
            guard rest.isEmpty || !search(rest, in: [g]).isEmpty,
                  let d = g.directions.first(where: { $0.id == s.id }) else { continue }
            for type in Set(lines.map(\.type)) {
                var to: [String] = []
                for l in lines where l.type == type {
                    let dest = cleanDestination(l.direction)
                    if !g.isHere(dest) && !to.contains(dest) { to.append(dest) }
                }
                guard !to.isEmpty else { continue }
                hits.append(LineHit(stop: g, direction: d, line: first.name, destination: to.joined(separator: " / "), type: type))
            }
        }
    }
    return hits.sorted {
        let order = $0.stop.name.localizedStandardCompare($1.stop.name)
        return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
    }
}

/// A station to start with, picked by odjezdypid.4xs.dev from the rough position of the internet connection.
struct Start: Decodable {
    let node: Int
    let guess: Bool   // false when the position says nothing useful

    static func fetch() async -> Start {
        let r = URLRequest(url: URL(string: "https://odjezdypid.4xs.dev/api/departures")!, timeoutInterval: 5)
        if let (data, _) = try? await URLSession.shared.data(for: r), let s = try? JSONDecoder().decode(Start.self, from: data) { return s }
        return Start(node: 458, guess: false)   // Smíchovské nádraží
    }

    /// A railway station can share its number with the city stop next to it. The busier one is the city stop.
    func stop(in groups: [StopGroup]) -> StopGroup? {
        groups.filter { $0.node == node }.max { a, b in
            a.stops.reduce(0) { $0 + $1.lines.count } < b.stops.reduce(0) { $0 + $1.lines.count }
        }
    }
}

// MARK: Golemio departures

struct Board: Decodable {
    let departures: [Departure]
}

struct Departure: Decodable {
    struct Times: Decodable { let predicted: Date?; let scheduled: Date }
    struct Delay: Decodable { let is_available: Bool; let minutes: Int? }
    struct Route: Decodable { let short_name: String?; let type: Int }
    struct Trip: Decodable { let headsign: String }
    let departure_timestamp: Times
    let delay: Delay
    let route: Route
    let trip: Trip

    var line: String { route.short_name ?? "" }
    var leaves: Date { departure_timestamp.predicted ?? departure_timestamp.scheduled }
    /// Whole minutes left, rounded down, so that nobody arrives late.
    func minutes(_ now: Date) -> Int { Int((leaves.timeIntervalSince(now) / 60).rounded(.down)) }

    var icon: String {
        [0: "🚋", 1: "🚇", 2: "🚆", 4: "⛴️", 7: "🚞", 11: "🚎"][route.type] ?? "🚌"
    }
    var type: String {
        [0: "tram", 1: "metro", 2: "train", 4: "ferry", 7: "funicular", 11: "trolleybus"][route.type] ?? "bus"
    }
    var status: String {
        guard delay.is_available else { return "timetable" }
        let m = delay.minutes ?? 0
        return m > 0 ? "+\(m) min late" : "on time"
    }
}

struct Choice: Codable, Equatable {
    var stop: String
    var directionID: String
    var destinations: String
    var gtfsIds: [String]
    var lines: [String]
    var type: String
    var lineTypes: [String: String]?   // missing in choices saved by version 1.1
    var hidden: [String] = []
}

// Settings that a saved stop doesn't have yet get their default, so a new version never loses the stop.
extension Choice {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stop = try c.decode(String.self, forKey: .stop)
        directionID = try c.decode(String.self, forKey: .directionID)
        gtfsIds = try c.decode([String].self, forKey: .gtfsIds)
        destinations = try c.decodeIfPresent(String.self, forKey: .destinations) ?? ""
        lines = try c.decodeIfPresent([String].self, forKey: .lines) ?? []
        type = try c.decodeIfPresent(String.self, forKey: .type) ?? "bus"
        lineTypes = try c.decodeIfPresent([String: String].self, forKey: .lineTypes)
        hidden = try c.decodeIfPresent([String].self, forKey: .hidden) ?? []
    }
}

extension Watch {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        choice = try c.decode(Choice.self, forKey: .choice)
        walk = try c.decodeIfPresent(Int.self, forKey: .walk) ?? 3
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 3
    }
}

/// A stop to watch, with its own settings.
struct Watch: Codable, Equatable {
    var choice: Choice
    var walk = 3    // hide departures sooner than this many minutes
    var count = 3   // how many to show in the menu bar

    static let limit = 2

    static func load(_ d: UserDefaults) -> [Watch] {
        if let data = d.data(forKey: "watches") { return (try? JSONDecoder().decode([Watch].self, from: data)) ?? [] }
        // Up to version 1.4 there was one stop, saved in separate keys.
        guard let data = d.data(forKey: "choice"), let c = try? JSONDecoder().decode(Choice.self, from: data) else { return [] }
        return [Watch(choice: c, walk: d.object(forKey: "walk") as? Int ?? 3, count: d.object(forKey: "count") as? Int ?? 3)]
    }

    static func save(_ w: [Watch], _ d: UserDefaults) {
        d.set(try? JSONEncoder().encode(w), forKey: "watches")
    }
}

/// Names the stops in the menu bar when there are two, where space is short.
func shortName(_ stop: String) -> String {
    stop.count <= 12 ? stop : stop.prefix(10).trimmingCharacters(in: .whitespaces) + "…"
}

func icon(forType t: String) -> String {
    ["tram": "🚋", "metro": "🚇", "train": "🚆", "ferry": "⛴️", "funicular": "🚞", "trolleybus": "🚎"][t] ?? "🚌"
}

enum FetchError: Error, Equatable {
    case badKey, stopGone, http(Int), trial(Int), offline, unreadable
    var text: String {
        switch self {
        case .badKey: return "Golemio rejected the API key"
        case .stopGone: return "Golemio doesn't know this stop any more. Choose it again."
        case .http(let c): return "Golemio error \(c)"
        case .trial: return "The trial is busy at the moment"
        case .offline: return "No connection"
        case .unreadable: return "Golemio sent an answer this app can't read"
        }
    }
}

func decodeBoard(_ data: Data) throws -> [Departure] {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    return try d.decode(Board.self, from: data).departures
}

func fetchDepartures(ids: [String], key: String) async throws -> [Departure] {
    var c = URLComponents(string: "https://api.golemio.cz/v2/pid/departureboards")!
    c.queryItems = ids.map { URLQueryItem(name: "ids[]", value: $0) } + [
        URLQueryItem(name: "skip", value: "canceled"),
        URLQueryItem(name: "minutesAfter", value: "360"),
        URLQueryItem(name: "limit", value: "60"),
    ]
    var r = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
    r.setValue(key, forHTTPHeaderField: "X-Access-Token")
    guard let (data, resp) = try? await URLSession.shared.data(for: r) else { throw FetchError.offline }
    switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
    case 200: break
    case 401, 403: throw FetchError.badKey
    case 404: throw FetchError.stopGone
    case let code: throw FetchError.http(code)
    }
    guard let list = try? decodeBoard(data) else { throw FetchError.unreadable }
    return list
}

/// Live departures for people who don't have a key yet, answered by odjezdypid.4xs.dev.
enum Trial {
    static let length: TimeInterval = 300

    struct Row: Decodable { let type: Int; let line: String?; let to: String; let leaves: Date; let late: Int? }

    static func left(since start: Date?, now: Date = Date()) -> TimeInterval {
        guard let start else { return length }
        return min(length, max(0, length - now.timeIntervalSince(start)))
    }

    static func decode(_ data: Data) throws -> [Departure] {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode([Row].self, from: data).map {
            Departure(departure_timestamp: .init(predicted: $0.leaves, scheduled: $0.leaves),
                      delay: .init(is_available: $0.late != nil, minutes: $0.late),
                      route: .init(short_name: $0.line, type: $0.type), trip: .init(headsign: $0.to))
        }
    }

    static func fetch(ids: [String]) async throws -> [Departure] {
        var c = URLComponents(string: "https://odjezdypid.4xs.dev/api/departures")!
        c.queryItems = [URLQueryItem(name: "ids", value: ids.joined(separator: ","))]
        let r = URLRequest(url: c.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        guard let (data, resp) = try? await URLSession.shared.data(for: r) else { throw FetchError.offline }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw code == 404 ? FetchError.stopGone : FetchError.trial(code) }
        guard let list = try? decode(data) else { throw FetchError.unreadable }
        return list
    }
}

// MARK: What the menu bar shows

let clock: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_GB")
    f.timeZone = TimeZone(identifier: "Europe/Prague")
    f.dateFormat = "HH:mm"
    return f
}()

func upcoming(_ all: [Departure], choice: Choice, now: Date) -> [Departure] {
    all.filter { !choice.hidden.contains($0.line) && $0.minutes(now) >= 0 }
        .sorted { $0.leaves < $1.leaves }
}

enum Display: String, CaseIterable {
    case minutes, time, both
    var name: String { ["minutes": "Minutes", "time": "Time", "both": "Both"][rawValue]! }
}

struct MenuBarText {
    let minutes: String, time: String
}

func menuBarTexts(_ list: [Departure], walk: Int, count: Int, now: Date) -> [MenuBarText] {
    list.filter { $0.minutes(now) >= walk }.prefix(count).map {
        let m = $0.minutes(now), start = "\($0.icon) \($0.line) - ", time = start + clock.string(from: $0.leaves)
        return MenuBarText(minutes: m > 60 ? time : start + "\(m) min", time: time)
    }
}
