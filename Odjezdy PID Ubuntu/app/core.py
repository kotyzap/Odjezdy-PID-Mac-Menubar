"""Odjezdy PID for Ubuntu - data and logic, no UI. Mirrors Core.swift of the Mac app. 4xs.dev"""
import gzip
import json
import re
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime
from zoneinfo import ZoneInfo

SITE = "https://odjezdypid.4xs.dev/api/departures"
GOLEMIO = "https://api.golemio.cz/v2/pid/departureboards"
STOPS = "https://data.pid.cz/stops/json/stops.json"
TRIAL = 300      # seconds
MAX_STOPS = 2
PRAGUE = ZoneInfo("Europe/Prague")

ICONS = {"tram": "🚋", "metro": "🚇", "train": "🚆", "ferry": "⛴️", "funicular": "🚞", "trolleybus": "🚎", "bus": "🚌"}
ROUTE_TYPES = {0: "tram", 1: "metro", 2: "train", 4: "ferry", 7: "funicular", 11: "trolleybus"}

# name: (light, dark). The line colors are those that PID uses, lighter in dark mode where they would disappear.
COLORS = {
    "metroA": ("#00985f", "#15b377"), "metroB": ("#f5b21a", "#ffc53a"), "metroC": ("#d5213d", "#f04058"),
    "sky": ("#dcebf8", "#0c2138"), "paper": ("#ffffff", "#081523"), "ink": ("#10263c", "#eaf2fa"), "soft": ("#47607a", "#a3b8cc"),
    "accent": ("#0d5499", "#2b7fe0"), "link": ("#0d5499", "#7db4f5"), "field": ("#7d93a8", "#5c7690"),
    "bus": ("#007da8", "#1c93bf"), "tram": ("#7a0603", "#c8423e"), "train": ("#251e62", "#6f67c4"), "trolleybus": ("#80166f", "#b84aa6"),
    "ferry": ("#00b3cb", "#00b3cb"), "funicular": ("#c9d022", "#c9d022"),
}


def color_name(line, kind):
    if kind == "metro":
        return {"A": "metroA", "B": "metroB"}.get(line, "metroC")
    return kind if kind in COLORS else "bus"


# Line badges for the menu: characters of the font that linux/make-font.py draws. Each color has 64 of them.
BADGE_START = 0x100000
BADGE_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 "
BADGE_COLORS = [(kind, dark) for kind in ("metroA", "metroB", "metroC", "bus", "tram", "train", "trolleybus", "ferry", "funicular") for dark in (0, 1)]
DARK_TEXT = ("metroB", "ferry", "funicular")


def badge(line, kind, dark):
    """The line name as a colored badge. Names with other characters stay plain."""
    if not line or any(c not in BADGE_CHARS for c in line):
        return line
    start, n = BADGE_START + 64 * BADGE_COLORS.index((color_name(line, kind), int(dark))), min(len(line), 4)
    ends = len(BADGE_CHARS) + n - 1
    return "".join(chr(start + j) for j in [ends, *map(BADGE_CHARS.index, line), ends + 4])


def icon(kind):
    return ICONS.get(kind, "🚌")


# Downloads

class FetchError(Exception):
    """kind: badKey, stopGone, http, trial, offline or unreadable"""
    def __init__(self, kind, code=0):
        super().__init__(kind)
        self.kind = kind
        self.text = {
            "badKey": "Golemio rejected the API key",
            "stopGone": "Golemio doesn't know this stop any more. Choose it again.",
            "http": f"Golemio error {code}",
            "trial": "The trial is busy at the moment",
            "offline": "No connection",
            "unreadable": "Golemio sent an answer this app can't read",
        }[kind]


def get(url, key=None, timeout=10):
    r = urllib.request.Request(url, headers={"User-Agent": "OdjezdyPID-Linux", "Accept-Encoding": "gzip"})
    if key:
        r.add_unredirected_header("X-Access-Token", key)
    with urllib.request.urlopen(r, timeout=timeout) as a:
        data = a.read()
        return gzip.decompress(data) if a.headers.get("Content-Encoding") == "gzip" else data


def download(url, key=None):
    try:
        return get(url, key)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            raise FetchError("stopGone")
        if key is None:
            raise FetchError("trial", e.code)
        raise FetchError("badKey" if e.code in (401, 403) else "http", e.code)
    except (OSError, ValueError):   # ValueError: a key with characters that a header can't hold
        raise FetchError("offline")


def parse_time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00")).timestamp()


def departure(kind, line, to, leaves, late):
    return {"type": ROUTE_TYPES.get(kind, "bus"), "line": line or "", "to": to, "leaves": parse_time(leaves), "late": late}


def decode_board(data):
    return [departure(d["route"]["type"], d["route"].get("short_name"), d["trip"]["headsign"],
                      d["departure_timestamp"].get("predicted") or d["departure_timestamp"]["scheduled"],
                      (d["delay"].get("minutes") or 0) if d["delay"]["is_available"] else None)
            for d in json.loads(data)["departures"]]


def decode_trial(data):
    return [departure(d["type"], d["line"], d["to"], d["leaves"], d["late"]) for d in json.loads(data)]


def fetch_departures(ids, key):
    """With a key from Golemio, without one from odjezdypid.4xs.dev (the 5-minute trial)."""
    if key:
        query = [("ids[]", i) for i in ids] + [("skip", "canceled"), ("minutesAfter", 360), ("limit", 60)]
        data = download(f"{GOLEMIO}?{urllib.parse.urlencode(query)}", key)
    else:
        data = download(f"{SITE}?{urllib.parse.urlencode({'ids': ','.join(ids)})}")
    try:
        return (decode_board if key else decode_trial)(data)
    except (ValueError, KeyError, TypeError, AttributeError):
        raise FetchError("unreadable")


def check_key(key):
    try:
        fetch_departures(["U360Z1P"], key)
    except FetchError as e:
        if e.kind != "stopGone":   # then the key was accepted
            raise


def fetch_start():
    """A station to start with, picked by the website from the rough position of the internet connection."""
    try:
        s = json.loads(get(SITE, timeout=5))
        return {"node": int(s["node"]), "guess": bool(s["guess"])}
    except (OSError, ValueError, KeyError, TypeError):
        return {"node": 458, "guess": False}   # Smíchovské nádraží


def trial_left(start, now=None):
    if start is None:
        return TRIAL
    return min(TRIAL, max(0, TRIAL - ((now or time.time()) - start)))


# PID stop list

def parse_stops(data):
    """Keeps what the app uses, without stops that no line uses at the moment."""
    groups = []
    for g in json.loads(data)["stopGroups"]:
        stops = [{"id": s["id"], "platform": s.get("platform") or "", "gtfsIds": s["gtfsIds"],
                  "lines": [{"name": l["name"], "type": l["type"], "direction": l["direction"], "night": bool(l.get("isNight"))}
                            for l in s["lines"]]} for s in g["stops"]]
        if any(s["lines"] for s in stops):
            groups.append({"name": g["name"].replace("  ", " "), "municipality": g.get("municipality") or "", "node": g["node"], "stops": stops})
    return groups


def fold(s):
    return "".join(c for c in unicodedata.normalize("NFKD", s) if not unicodedata.combining(c)).casefold()


def natural(s):
    return [(0, int(p), "") if p.isdigit() else (1, 0, p) for p in re.findall(r"[0-9]+|[^0-9]+", fold(s))]


def clean(destination):
    return destination.removeprefix("Praha,").replace(",", ", ")


def unique(items):
    return list(dict.fromkeys(items))


def is_here(group, destination):
    # The funicular's stops are named "Petřín LD", but its destination is just "Petřín".
    return group["name"] in (destination, destination + " LD")


def leaving(group, stop):
    return [l for l in stop["lines"] if not is_here(group, clean(l["direction"]))]


def label(stop, lines):
    """Names the daytime destinations; most lines first, otherwise in timetable order."""
    # PID lists train stations as one stop without platforms, so there is no direction to choose.
    if not stop["platform"] and lines[0]["type"] == "train":
        return "all trains"
    to = [clean(l["direction"]) for l in ([l for l in lines if not l["night"]] or lines)]
    ranked = sorted(unique(to), key=lambda d: -to.count(d))
    return " / ".join(ranked[:3]) + (" …" if len(ranked) > 3 else "")


def directions(group):
    def make(stop, lines):
        return {"id": stop["id"], "platform": stop["platform"], "gtfsIds": stop["gtfsIds"], "destinations": label(stop, lines),
                "lines": unique(l["name"] for l in lines), "type": lines[0]["type"],
                "lineTypes": {l["name"]: l["type"] for l in reversed(lines)}}
    stops = [s for s in group["stops"] if s["gtfsIds"]]
    # Lines that end here only drop people off, so they are not a direction to travel in.
    found = [make(s, leaving(group, s)) for s in stops if leaving(group, s)] or [make(s, s["lines"]) for s in stops if s["lines"]]
    return sorted(found, key=lambda d: natural(d["platform"]))


def updated(group, choice):
    """The same choice with the lines and ids that the platform has now. They can change after it was saved."""
    d = next((d for d in directions(group) if d["id"] == choice["id"]), None)
    if not d:
        return choice
    new = {**choice, **{k: d[k] for k in ("gtfsIds", "lines", "type", "lineTypes")}}
    stop = next(s for s in group["stops"] if s["id"] == d["id"])
    on = [l for l in leaving(group, stop) if l["name"] not in choice["hidden"]]
    if on:
        new["destinations"] = label(stop, on)
    return new


def size(group):
    return sum(len(s["lines"]) for s in group["stops"])


def kinds(group):
    here = {l["type"] for s in group["stops"] for l in s["lines"]}
    return [k for k in ("metro", "tram", "train", "bus", "trolleybus", "ferry", "funicular") if k in here]


def start_stop(start, groups):
    # A railway station can share its number with the city stop next to it. The busier one is the city stop.
    return max((g for g in groups if g["node"] == start["node"]), key=size, default=None)


def search(query, groups, limit=60):
    """Every typed word must start a word of the stop name. Names starting with the query come first, then busier stops."""
    q = fold(query).strip()
    words = q.split()
    if not words:
        return []
    hits = []
    for g in groups:
        name = fold(g["name"])
        parts = re.findall(r"[^\W_]+", name)
        if all(any(p.startswith(w) for p in parts) for w in words):
            hits.append((not name.startswith(q), -size(g), g))
    return [h[2] for h in sorted(hits, key=lambda h: h[:2])[:limit]]


def search_line(query, groups):
    """Finds the line that the query starts with, such as "22", "s9" or "22 malo". Words after it filter the stops."""
    q = fold(query).strip()
    hits = []
    if not q:
        return hits
    for g in groups:
        for s in g["stops"]:
            lines = [l for l in s["lines"] if q == fold(l["name"]) or q.startswith(fold(l["name"]) + " ")]
            if not lines:
                continue
            rest = q[len(fold(lines[0]["name"])):].strip()
            if rest and not search(rest, [g]):
                continue
            d = next((d for d in directions(g) if d["id"] == s["id"]), None)
            if not d:
                continue
            for kind in unique(l["type"] for l in lines):
                to = unique(clean(l["direction"]) for l in lines if l["type"] == kind and not is_here(g, clean(l["direction"])))
                if to:
                    hits.append({"stop": g, "direction": d, "line": lines[0]["name"], "to": " / ".join(to), "type": kind})
    return sorted(hits, key=lambda h: (natural(h["stop"]["name"]), h["direction"]["id"], h["type"]))


# Saved settings. What a saved file doesn't have yet gets its default, so a new version never loses the stop.

def make_choice(group, direction, hidden=()):
    return {"stop": group["name"], "hidden": list(hidden),
            **{k: direction[k] for k in ("id", "destinations", "gtfsIds", "lines", "type", "lineTypes")}}


def load_settings(text):
    try:
        s = json.loads(text)
        watches = []
        for w in s.get("watches", [])[:MAX_STOPS]:
            c = w["choice"]
            c = {"stop": c["stop"], "id": c["id"], "gtfsIds": c["gtfsIds"], "destinations": c.get("destinations", ""), "lines": c.get("lines", []),
                 "type": c.get("type", "bus"), "lineTypes": c.get("lineTypes", {}), "hidden": c.get("hidden", [])}
            watches.append({"choice": c, "walk": w.get("walk", 3), "count": w.get("count", 3)})
    except (ValueError, KeyError, TypeError, AttributeError):
        s, watches = {}, []
    return {"watches": watches, "display": s.get("display", "minutes"), "showNames": s.get("showNames", True), "trialStart": s.get("trialStart")}


# What the top bar shows

def minutes(d, now):
    """Whole minutes left, rounded down, so that nobody arrives late."""
    return int((d["leaves"] - now) // 60)


def clock(d):
    return datetime.fromtimestamp(d["leaves"], PRAGUE).strftime("%H:%M")


def status(d):
    return "timetable" if d["late"] is None else f"+{d['late']} min late" if d["late"] > 0 else "on time"


def upcoming(departures, choice, now):
    return sorted((d for d in departures if d["line"] not in choice["hidden"] and minutes(d, now) >= 0), key=lambda d: d["leaves"])


def bar_texts(departures, watch, now):
    """(as minutes, as time) for each departure in the top bar"""
    out = []
    for d in [d for d in departures if minutes(d, now) >= watch["walk"]][:watch["count"]]:
        m, begin = minutes(d, now), f"{icon(d['type'])} {d['line']} - "
        out.append((begin + (clock(d) if m > 60 else f"{m} min"), begin + clock(d)))
    return out


def short_name(stop):
    return stop if len(stop) <= 12 else stop[:10].strip() + "…"
