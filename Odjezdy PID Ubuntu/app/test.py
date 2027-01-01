"""python3 test.py [stops.json] - live checks use the website's trial, which allows 60 answers a day."""
import sys
import json
import time
import core as c

failed = 0
def check(name, ok, got=""):
    global failed
    print(f"ok   {name}" if ok else f"FAIL {name} {got}")
    failed += not ok

now = c.parse_time("2027-01-01T07:38:00+01:00")
def dep(line, kind, at, predicted=None, delay=None):
    day = lambda t: f"2027-01-01T{t}+01:00"
    return {"departure_timestamp": {"predicted": predicted and day(predicted), "scheduled": day(at)}, "delay": {"is_available": delay is not None, "minutes": delay},
            "route": {"short_name": line, "type": kind}, "trip": {"headsign": "X"}}
board = c.decode_board(json.dumps({"departures": [dep("1", 3, "07:40:00"), dep("136", 3, "07:41:00", "07:46:00", 5), dep("22", 0, "07:48:00"),
                                                  dep("A", 1, "07:50:00"), dep("58", 11, "09:00:00")]}))
choice = {"stop": "S", "id": "1", "hidden": []}
def title(at=now, n=3, text=0, lst=board):
    return "    ".join(t[text] for t in c.bar_texts(c.upcoming(lst, choice, at), {"walk": 3, "count": n}, at))
check("title uses predicted time, hides under 3 min", title() == "🚌 136 - 8 min    🚋 22 - 10 min    🚇 A - 12 min", title())
check("as times, with the delay", title(text=1) == "🚌 136 - 07:46    🚋 22 - 07:48    🚇 A - 07:50", title(text=1))
check("minutes round down", title(now + 31) == "🚌 136 - 7 min    🚋 22 - 9 min    🚇 A - 11 min", title(now + 31))
check("2 min 59 s left is too soon", "136" not in title(now + 301))
check("gone after leaving", c.upcoming(board, choice, now + 481)[0]["line"] == "22")
check("count", title(n=1) == "🚌 136 - 8 min")
choice["hidden"] = ["136", "22", "A"]
check("hidden lines; over an hour shows clock", title() == "🚎 58 - 09:00", title())
choice["hidden"] = []
trial = c.decode_trial('[{"type":3,"line":"136","to":"X","leaves":"2027-01-01T06:46:00Z","late":5},{"type":0,"line":"22","to":"X","leaves":"2027-01-01T07:48:00+01:00","late":null}]')
check("trial departures", title(lst=trial) == "🚌 136 - 8 min    🚋 22 - 10 min" and [c.status(d) for d in trial] == ["+5 min late", "timetable"])
check("trial time", [c.trial_left(None), c.trial_left(now, now + 60), c.trial_left(now, now + 400), c.trial_left(now + 50, now)] == [300, 240, 0, 300])
check("broken or missing settings", c.load_settings("") == c.load_settings("[]") == c.load_settings('{"watches":[{}]}') == {"watches": [], "display": "minutes", "showNames": True, "trialStart": None})
s = c.load_settings('{"watches":[{"choice":{"stop":"S","id":"1","gtfsIds":["U1Z1P"]},"new":1}]}')["watches"][0]
check("a stop with missing settings still loads", s["walk"] == 3 and s["count"] == 3 and s["choice"]["hidden"] == [])
g = {"name": "S", "municipality": "", "node": 1, "stops": [{"id": "1/2", "platform": "B", "gtfsIds": ["U1Z2P_260101"],
     "lines": [{"name": "1", "type": "bus", "direction": "Praha,X", "night": False}, {"name": "2", "type": "bus", "direction": "Y", "night": False}]}]}
new = c.updated(g, {"stop": "S", "id": "1/2", "destinations": "Old", "gtfsIds": ["U1Z2P"], "lines": ["1"], "type": "bus", "hidden": ["1"]})
check("a saved stop gets new ids and lines, keeps hidden ones", (new["gtfsIds"], new["lines"], new["hidden"], new["destinations"]) == (["U1Z2P_260101"], ["1", "2"], ["1"], "Y"), new)
b = c.badge("22", "tram", False)
check("badge", [ord(x) - c.BADGE_START - 64 * 8 for x in b] == [38, 28, 28, 42] and c.badge("B", "metro", True) != c.badge("B", "metro", False), [hex(ord(x)) for x in b])
check("a name the font can't draw stays plain", c.badge("č1", "bus", False) == "č1" and c.badge("", "bus", False) == "")
check("short names", c.short_name("Anděl") == "Anděl" and c.short_name("Nádraží Holešovice") == "Nádraží Ho…")

if len(sys.argv) > 1:
    t = time.time()
    G = c.parse_stops(open(sys.argv[1], "rb").read())
    print(f"     {len(G)} stops parsed in {time.time() - t:.2f} s")
    check("every stop has a direction", all(c.directions(g) for g in G))
    check("stop 458 is the fallback", c.start_stop({"node": 458}, G)["name"] == "Smíchovské nádraží")
    check("search ignores accents", c.search("namesti miru", G)[0]["name"] == "Náměstí Míru")
    for q in ["22", "s9", "A", "22 malo", "P2"]:
        t = time.time(); h = c.search_line(q, G)
        check(f"line {q}: {len(h)} hits in {1000 * (time.time() - t):.0f} ms, unique", h and len({(x['direction']['id'], x['type']) for x in h}) == len(h))
    for q, k in [("P1", "ferry"), ("P2", "ferry"), ("LD", "funicular")]:
        check(f"{q} is a {k}", any(h["type"] == k for h in c.search_line(q, G)))
    check("funicular: only the way down from Petřín", [d["destinations"] for d in c.directions(c.search("Petřín LD", G)[0])] == ["Újezd"])
    castle = c.search("Pražský hrad", G)[0]
    check("line + stop", [h["to"] for h in c.search_line("22 pražský hrad", G)] == ["Nádraží Hostivař", "Bílá Hora"], [h["to"] for h in c.search_line("22 pražský hrad", G)])
    check("a stop name is not a line", not c.search_line("malostranska", G) and not c.search_line("99999", G))
    print("     start:", c.fetch_start())
    for name in ["Pražský hrad", "Anděl", "Petřín LD"]:
        d = c.directions(c.search(name, G)[0])[-1]
        live, t = c.fetch_departures(d["gtfsIds"], None), time.time()
        print(f"LIVE {name} → {d['destinations']}:", "    ".join(x[0] for x in c.bar_texts(c.upcoming(live, choice, t), {"walk": 3, "count": 3}, t)))
        check(f"live {name}", isinstance(live, list))   # empty at night, when the line does not run
    try:
        c.fetch_departures(["U99999Z1P"], None); check("unknown stop", False)
    except c.FetchError as e:
        check("unknown stop", e.kind == "stopGone", e.kind)
print(f"{failed} FAILED" if failed else "ALL PASSED")
sys.exit(bool(failed))
