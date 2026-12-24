"""Stops a build whose map stays empty from being published."""
import json, sys
m = json.load(open(sys.argv[1]))["map"][0]
last = m.get("at 20 s") or {}
n, c = last.get("roads", 0), (last.get("colours") or [0])[0]
print("map:", n, "roads,", c, "colours")
if n < 5 or c < 6: sys.exit("The map is empty, so this build is not published.")
