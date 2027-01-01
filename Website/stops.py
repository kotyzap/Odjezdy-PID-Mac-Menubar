# Makes public/stops.json, the list for "departures near me": python3 stops.py
import json, pathlib, urllib.request

data = json.load(urllib.request.urlopen("https://data.pid.cz/stops/json/stops.json"))
rows = [[g["name"], round(g["avgLat"], 4), round(g["avgLon"], 4), g["node"]]
        for g in data["stopGroups"] if any(s["lines"] for s in g["stops"])]
out = pathlib.Path(__file__).parent / "public/stops.json"
out.write_text(json.dumps(rows, ensure_ascii=False, separators=(",", ":")))
print(len(rows), "stops")
