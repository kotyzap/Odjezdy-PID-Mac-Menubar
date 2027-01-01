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
    dep("1", 3, "07:40:00"), dep("189", 3, "07:41:00", predicted: "07:46:00", delay: 5),
    dep("22", 0, "07:48:00"), dep("A", 1, "07:50:00"), dep("58", 11, "09:00:00"),
].joined(separator: ",") + "]}"
let list = try decodeBoard(Data(json.utf8))
var c = Choice(stop: "S", directionID: "1", destinations: "D", gtfsIds: [], lines: [], type: "tram")
func title(_ n: Int = 3) -> String { menuBarTitle(upcoming(list, choice: c, now: now), type: c.type, walk: 3, count: n, now: now) }
check("title uses predicted time, hides under 3 min", title() == "🚌 189 - 8 min    🚋 22 - 10 min    🚇 A - 12 min", title())
check("count", title(1) == "🚌 189 - 8 min", title(1))
c.hidden = ["189", "22", "A"]
check("hidden lines; over an hour shows clock", title() == "🚎 58 - 09:00", title())
c.hidden.append("58")
check("nothing left", title() == "🚋 –", title())
check("status", list[1].status == "+5 min late" && list[0].status == "timetable")

if CommandLine.arguments.count > 1 {
    let t = Date()
    let g = try JSONDecoder().decode(StopList.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))).served
    print("     \(g.count) stops parsed in \(Int(-t.timeIntervalSinceNow * 1000)) ms")
    check("row ids unique", Set(g.map { $0.stops[0].id }).count == g.count)
    check("every stop has a direction", g.allSatisfy { !$0.directions.isEmpty }, g.filter { $0.directions.isEmpty }.map(\.name))
    for q in ["temp", "kacerov", "nám míru", "Anděl"] {
        let t = Date(); let hits = search(q, in: g)
        print("     search \(q) (\(Int(-t.timeIntervalSinceNow * 1000)) ms): \(hits.prefix(3).map(\.name))")
    }
    check("search ignores accents", search("kacerov", in: g).first?.name == "Kačerov")
    for q in ["22", "s9", "A", "22 malo", "189 TEMPO", "P2"] {
        let t = Date(); let h = searchLine(q, in: g)
        print("     line \(q) (\(Int(-t.timeIntervalSinceNow * 1000)) ms): \(h.count) hits, \(h.prefix(3).map { "\($0.stop.name) → \($0.destination) [\($0.direction.platform)]" })")
        check("line \(q): found, unique rows", !h.isEmpty && Set(h.map(\.id)).count == h.count)
    }
    for (q, t) in [("P1", "ferry"), ("P2", "ferry"), ("LD", "funicular")] {
        check("\(q) is a \(t)", searchLine(q, in: g).contains { $0.type == t })
    }
    let petrin = search("Petřín LD", in: g).first
    check("funicular: only the way down from Petřín", petrin?.directions.map(\.destinations) == ["Újezd"], petrin?.directions.map(\.destinations) ?? [])
    let old = #"{"stop":"Tempo","directionID":"749/2","destinations":"Kačerov","gtfsIds":["U749Z2P"],"lines":["113"],"type":"bus","hidden":["904"]}"#
    check("reads a choice saved by 1.1", (try? JSONDecoder().decode(Choice.self, from: Data(old.utf8)))?.hidden == ["904"])
    check("line + stop", searchLine("189 tempo", in: g).map(\.destination) == ["Sídliště Lhotka", "Kačerov"])
    check("a stop name is not a line", searchLine("tempo", in: g).isEmpty && searchLine("andel", in: g).isEmpty)
    check("unknown line", searchLine("99999", in: g).isEmpty)
    let tempo = search("Tempo", in: g)[0]
    check("Tempo has two directions", tempo.directions.count == 2)
    check("Tempo → Kačerov", tempo.directions.last?.destinations == "Kačerov")
    for s in [tempo, search("kacerov", in: g)[0], search("andel", in: g)[0]] {
        for d in s.directions { print("     \(s.name) → \(d.destinations)  [\(d.platform): \(d.lines.joined(separator: " "))]") }
    }
    if let key = ProcessInfo.processInfo.environment["GOLEMIO_KEY"] {
        for s in ["Tempo", "Anděl", "Praha hlavní nádraží", "Petřín LD", "V Podbabě"] {
            guard let stop = search(s, in: g).first else { check("found \(s)", false); continue }
            for d in (stop.directions.prefix(2) + stop.directions.suffix(1)) {
                do {
                    let l = try await fetchDepartures(ids: d.gtfsIds, key: key)
                    let ch = Choice(stop: s, directionID: d.id, destinations: d.destinations, gtfsIds: d.gtfsIds, lines: d.lines, type: d.type)
                    let n = Date()
                    print("LIVE \(stop.name) → \(d.destinations): \(menuBarTitle(upcoming(l, choice: ch, now: n), type: d.type, walk: 3, count: 3, now: n))")
                    check("live \(s) \(d.platform)", true)
                } catch { check("live \(s) \(d.platform)", false, error) }
            }
        }
        do { _ = try await fetchDepartures(ids: ["U749Z1P"], key: "bad"); check("bad key", false) }
        catch { check("bad key", error as? FetchError == .badKey, error) }
    }
}
print(failed == 0 ? "ALL PASSED" : "\(failed) FAILED")
exit(failed == 0 ? 0 : 1)
