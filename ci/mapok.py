"""Stops a build whose map stays empty from being published."""
import json, sys
m = json.load(open(sys.argv[1]))["map"][0]
last = m.get("at 20 s") or {}
n, c = last.get("roads", 0), (last.get("colours") or [0])[0]
print("rich:", last.get("rich"), last.get("city"), last.get("bad"))
import base64
for k, v in m.items():
    if k in ('at 31 s', 'at 32 s', 'at 33 s'): print(k, {a: b for a, b in v.items() if a != 'shot'})
    if isinstance(v, dict) and v.get("shot"): open("shots/city-" + k.split()[1] + ".jpg", "wb").write(base64.b64decode(v["shot"].split(",")[1]))
print("map:", n, "roads,", c, "colours")
at = last.get("at") or [0, 0, 0, 0]
print("view:", at, "errors:", len(m.get("drawErr") or []))
if at[2] < 15 or at[3] < 30 or m.get("drawErr"): sys.exit("The drive view does not follow the car, so this build is not published.")
for k in ("at 31 s", "at 32 s"):
    v = m.get(k) or {}
    if not v.get("rich") or v.get("err") or v.get("bad"): sys.exit("The 3D view was gone " + k + ", so this build is not published.")
if last.get("bad"): sys.exit("The new 3D view has an error, so this build is not published.")
if n < 1 or c < 6: sys.exit("The map is empty, so this build is not published.")
