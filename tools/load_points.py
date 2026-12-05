"""Load the GeoJSON exported from QGIS (EPSG:4326) into Supabase.
Setup:  pip install supabase
Run:    SUPABASE_URL=... SUPABASE_SERVICE_KEY=... python load_points.py ../data/water_points.geojson
Use the service_role key here only. Never put it in index.html.
Properties expected: name, type (borehole|protected_spring|tap|well), village, sub_county."""
import json, os, sys
from supabase import create_client

path = sys.argv[1] if len(sys.argv) > 1 else "../data/water_points.geojson"
sb = create_client(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_KEY"])

rows = []
for f in json.load(open(path))["features"]:
    if f["geometry"]["type"] != "Point":
        continue
    lng, lat = f["geometry"]["coordinates"][:2]
    p = f["properties"]
    rows.append({"name": p.get("name") or "Unnamed water point", "type": p.get("type") or "borehole",
                 "village": p.get("village"), "sub_county": p.get("sub_county"), "lat": lat, "lng": lng})

for i in range(0, len(rows), 200):
    sb.table("water_points").insert(rows[i:i+200]).execute()
print(f"Loaded {len(rows)} water points")
