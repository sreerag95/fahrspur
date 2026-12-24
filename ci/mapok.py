"""Stops a build whose map stays empty from being published."""
import json, sys
m = json.load(open(sys.argv[1]))["map"][0]
last = m.get("at 20 s") or {}
n, c = last.get("roads", 0), (last.get("colours") or [0])[0]
print("map:", n, "roads,", c, "colours")
at = last.get("at") or [0, 0, 0, 0]
print("view:", at, "errors:", len(m.get("drawErr") or []))
if at[2] < 15 or at[3] < 30 or m.get("drawErr"): sys.exit("The drive view does not follow the car, so this build is not published.")
if n < 1 or c < 6: sys.exit("The map is empty, so this build is not published.")
