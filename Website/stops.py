# Makes the stop lists: python3 stops.py
# public/stops.json: every stop, for "Try your location now".
# src/hubs.json: bigger stations with several types of transport, for the approximate location.
import json, pathlib, re, urllib.request

here = pathlib.Path(__file__).parent
data = json.load(urllib.request.urlopen("https://data.pid.cz/stops/json/stops.json"))
groups = [g for g in data["stopGroups"] if any(s["lines"] for s in g["stops"])]
row = lambda g: [re.sub(r",(?=\S)", ", ", g["name"]), round(g["avgLat"], 4), round(g["avgLon"], 4), g["node"]]
save = lambda path, rows: ((here / path).write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":"))), print(path, len(rows)))
save("public/stops.json", [row(g) for g in groups])

lines = lambda g: {(l["type"], l["name"]) for s in g["stops"] for l in s["lines"]}
nodes = {}
for g in groups:
    nodes.setdefault(g["node"], []).append(g)
hubs = []
for parts in nodes.values():
    all_lines = set().union(*map(lines, parts))
    types = {t for t, _ in all_lines} - {"ferry", "funicular"}
    prague = parts[0]["municipality"] == "Praha"
    if types & {"metro", "train"} and len(types) >= (3 if prague else 2) and len(all_lines) >= (12 if prague else 14):
        # A station has several names, such as Praha-Smíchov and Smíchovské nádraží: take the one with the most lines.
        hubs.append(row(max(parts, key=lambda g: len(lines(g)))))
save("src/hubs.json", sorted(hubs))
