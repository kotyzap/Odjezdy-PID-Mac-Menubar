// Run with ./build.sh test [stops.json]. Live checks run only when GOLEMIO_KEY is set.
import Foundation

var failed = 0
func check(_ name: String, _ ok: Bool, _ got: Any = "") {
    print(ok ? "ok   \(name)" : "FAIL \(name) \(got)")
    if !ok { failed += 1 }
}

let now = ISO8601DateFormatter().date(from: "2027-01-01T07:38:00+01:00")!
func dep(_ line: String, _ type: Int, _ time: String, predicted: String? = nil, delay: Int? = nil) -> String {
    """
    {"departure_timestamp":{"predicted":\(predicted.map { "\"2027-01-01T\($0)+01:00\"" } ?? "null"),"scheduled":"2027-01-01T\(time)+01:00"},
     "delay":{"is_available":\(delay != nil),"minutes":\(delay.map(String.init) ?? "null")},
     "route":{"short_name":"\(line)","type":\(type)},"trip":{"headsign":"X"}}
    """
}
let json = "{\"departures\":[" + [
    dep("1", 3, "07:40:00"), dep("136", 3, "07:41:00", predicted: "07:46:00", delay: 5),
    dep("22", 0, "07:48:00"), dep("A", 1, "07:50:00"), dep("58", 11, "09:00:00"),
].joined(separator: ",") + "]}"
let list = try decodeBoard(Data(json.utf8))
var c = Choice(stop: "S", directionID: "1", destinations: "D", gtfsIds: [], lines: [], type: "tram")
func join(_ l: [Departure], _ now: Date, _ n: Int = 3, _ text: (MenuBarText) -> String = { $0.minutes }) -> String {
    menuBarTexts(l, walk: 3, count: n, now: now).map(text).joined(separator: "    ")
}
func title(_ n: Int = 3) -> String { join(upcoming(list, choice: c, now: now), now, n) }
check("title uses predicted time, hides under 3 min", title() == "🚌 136 - 8 min    🚋 22 - 10 min    🚇 A - 12 min", title())
let times = join(upcoming(list, choice: c, now: now), now) { $0.time }
check("as times, with the delay", times == "🚌 136 - 07:46    🚋 22 - 07:48    🚇 A - 07:50", times)
check("minutes round down", join(upcoming(list, choice: c, now: now + 31), now + 31) == "🚌 136 - 7 min    🚋 22 - 9 min    🚇 A - 11 min", join(upcoming(list, choice: c, now: now + 31), now + 31))
check("2 min 59 s left is too soon", !join(upcoming(list, choice: c, now: now + 301), now + 301).contains("136"))
check("gone after leaving", upcoming(list, choice: c, now: now + 481).first?.line == "22")
check("count", title(1) == "🚌 136 - 8 min", title(1))
c.hidden = ["136", "22", "A"]
check("hidden lines; over an hour shows clock", title() == "🚎 58 - 09:00", title())
c.hidden.append("58")
check("nothing left", title().isEmpty, title())
let trial = try Trial.decode(Data(#"[{"type":3,"line":"136","to":"X","leaves":"2027-01-01T07:46:00+01:00","late":5},{"type":0,"line":"22","to":"X","leaves":"2027-01-01T07:48:00+01:00","late":null}]"#.utf8))
check("trial departures", join(trial, now) == "🚌 136 - 8 min    🚋 22 - 10 min" && trial.map(\.status) == ["+5 min late", "timetable"], join(trial, now))
check("trial time", Trial.left(since: nil) == 300 && Trial.left(since: now, now: now + 60) == 240 && Trial.left(since: now, now: now + 400) == 0 && Trial.left(since: now + 50, now: now) == 300)
let suite = UserDefaults(suiteName: "odjezdy-pid-tests")!
suite.removePersistentDomain(forName: "odjezdy-pid-tests")
check("no stop saved", Watch.load(suite).isEmpty)
c.hidden = ["97"]
suite.set(try JSONEncoder().encode(c), forKey: "choice")
check("1.4 stop with default settings", Watch.load(suite) == [Watch(choice: c, walk: 3, count: 3)])
suite.set(5, forKey: "walk"); suite.set(2, forKey: "count")
check("1.4 stop and settings carry over", Watch.load(suite) == [Watch(choice: c, walk: 5, count: 2)])
let two = [Watch(choice: c, walk: 3, count: 2), Watch(choice: c, walk: 7, count: 1)]
Watch.save(two, suite)
check("two stops are saved", Watch.load(suite) == two)
suite.set(Data(#"[{"choice":{"stop":"S","directionID":"1","gtfsIds":["U1Z1P"]},"new":1}]"#.utf8), forKey: "watches")
check("a stop with missing settings still loads", Watch.load(suite).first.map { $0.choice.stop == "S" && $0.walk == 3 && $0.count == 3 && $0.choice.hidden.isEmpty } == true)
let p = Platform(id: "1/2", platform: "B", gtfsIds: ["U1Z2P_260101"], lines: [Line(name: "1", type: "bus", direction: "Praha,X", isNight: nil), Line(name: "2", type: "bus", direction: "Y", isNight: nil)])
let saved = Choice(stop: "S", directionID: "1/2", destinations: "Old", gtfsIds: ["U1Z2P"], lines: ["1"], type: "bus", hidden: ["1"])
let now2 = StopGroup(name: "S", municipality: nil, node: 1, stops: [p]).updated(saved)
check("a saved stop gets new ids and lines, and keeps hidden ones", now2.gtfsIds == ["U1Z2P_260101"] && now2.lines == ["1", "2"] && now2.hidden == ["1"] && now2.destinations == "Y", now2)
suite.removePersistentDomain(forName: "odjezdy-pid-tests")
check("short names", shortName("Anděl") == "Anděl" && shortName("Nádraží Holešovice") == "Nádraží Ho…", shortName("Nádraží Holešovice"))
check("status", list[1].status == "+5 min late" && list[0].status == "timetable")

if CommandLine.arguments.count > 1 {
    let t = Date()
    let g = try JSONDecoder().decode(StopList.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))).served
    print("     \(g.count) stops parsed in \(Int(-t.timeIntervalSinceNow * 1000)) ms")
    check("row ids unique", Set(g.map { $0.stops[0].id }).count == g.count)
    check("every stop has a direction", g.allSatisfy { !$0.directions.isEmpty }, g.filter { $0.directions.isEmpty }.map(\.name))
    for q in ["malo", "prazsky hrad", "nám míru", "Anděl"] {
        let t = Date(); let hits = search(q, in: g)
        print("     search \(q) (\(Int(-t.timeIntervalSinceNow * 1000)) ms): \(hits.prefix(3).map(\.name))")
    }
    check("stop 458 is the fallback", Start(node: 458, guess: false).stop(in: g)?.name == "Smíchovské nádraží")
    if CommandLine.arguments.count > 2 {   // the website's hubs.json
        let hubs = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))) as! [[Any]]
        for h in hubs { print("     hub \(h[0]): \(Start(node: h[3] as! Int, guess: true).stop(in: g)?.name ?? "MISSING")") }
    }
    print("     start: \(await Start.fetch())")
    check("search ignores accents", search("namesti miru", in: g).first?.name == "Náměstí Míru")
    for q in ["22", "s9", "A", "22 malo", "22 PRAŽSKÝ", "P2"] {
        let t = Date(); let h = searchLine(q, in: g)
        print("     line \(q) (\(Int(-t.timeIntervalSinceNow * 1000)) ms): \(h.count) hits, \(h.prefix(3).map { "\($0.stop.name) → \($0.destination) [\($0.direction.platform)]" })")
        check("line \(q): found, unique rows", !h.isEmpty && Set(h.map(\.id)).count == h.count)
    }
    for (q, t) in [("P1", "ferry"), ("P2", "ferry"), ("LD", "funicular")] {
        check("\(q) is a \(t)", searchLine(q, in: g).contains { $0.type == t })
    }
    let petrin = search("Petřín LD", in: g).first
    check("funicular: only the way down from Petřín", petrin?.directions.map(\.destinations) == ["Újezd"], petrin?.directions.map(\.destinations) ?? [])
    let old = #"{"stop":"Pražský hrad","directionID":"598/2","destinations":"Bílá Hora","gtfsIds":["U598Z2P"],"lines":["22"],"type":"tram","hidden":["97"]}"#
    check("reads a choice saved by 1.1", (try? JSONDecoder().decode(Choice.self, from: Data(old.utf8)))?.hidden == ["97"])
    check("line + stop", searchLine("22 pražský hrad", in: g).map(\.destination) == ["Nádraží Hostivař", "Bílá Hora"], searchLine("22 pražský hrad", in: g).map(\.destination))
    check("a stop name is not a line", searchLine("malostranska", in: g).isEmpty && searchLine("andel", in: g).isEmpty)
    let castle = search("Pražský hrad", in: g)[0]
    var one = Choice(stop: castle.name, directionID: "598/2", destinations: "", gtfsIds: [], lines: [], type: "tram", hidden: ["23", "97"])
    check("heading names the lines that are on", castle.destinations(for: one) == "Bílá Hora", castle.destinations(for: one) ?? "nil")
    one.hidden = []
    check("heading with all lines on", castle.destinations(for: one) == castle.directions.last?.destinations)
    one.hidden = castle.stops.flatMap { $0.lines.map(\.name) }
    check("heading with no line on", castle.destinations(for: one) == nil)
    check("unknown line", searchLine("99999", in: g).isEmpty)
    check("Pražský hrad has two directions", castle.directions.count == 2)
    check("Pražský hrad → Bílá Hora", castle.directions.last?.destinations.hasPrefix("Bílá Hora") == true, castle.directions.map(\.destinations))
    for s in [castle, search("andel", in: g)[0]] {
        for d in s.directions { print("     \(s.name) → \(d.destinations)  [\(d.platform): \(d.lines.joined(separator: " "))]") }
    }
    if let key = ProcessInfo.processInfo.environment["GOLEMIO_KEY"] {
        for s in ["Pražský hrad", "Anděl", "Praha hlavní nádraží", "Petřín LD", "V Podbabě"] {
            guard let stop = search(s, in: g).first else { check("found \(s)", false); continue }
            for d in (stop.directions.prefix(2) + stop.directions.suffix(1)) {
                do {
                    let l = try await fetchDepartures(ids: d.gtfsIds, key: key)
                    let ch = Choice(stop: s, directionID: d.id, destinations: d.destinations, gtfsIds: d.gtfsIds, lines: d.lines, type: d.type)
                    let n = Date()
                    print("LIVE \(stop.name) → \(d.destinations): \(join(upcoming(l, choice: ch, now: n), n))")
                    check("live \(s) \(d.platform)", true)
                } catch { check("live \(s) \(d.platform)", false, error) }
            }
        }
        do { _ = try await fetchDepartures(ids: ["U360Z1P"], key: "bad"); check("bad key", false) }
        catch { check("bad key", error as? FetchError == .badKey, error) }
    }
}
print(failed == 0 ? "ALL PASSED" : "\(failed) FAILED")
exit(failed == 0 ? 0 : 1)
