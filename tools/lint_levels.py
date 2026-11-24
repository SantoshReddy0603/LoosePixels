"""Checks every room file listed in levels/index.txt for shape and legend errors."""
import os
import sys

ROOT = os.path.join(os.path.dirname(__file__), "..", "levels")
LEGEND = set("#=x%abcABC><VUEPoO*[sSwqmM^{}&123456. ")


def check(path):
    errs = []
    text = open(path).read().split("\n")
    if "---" not in [l.strip() for l in text]:
        return ["missing ---"]
    i = [l.strip() for l in text].index("---")
    rows = [r.rstrip("\r") for r in text[i + 1:]]
    while rows and rows[-1] == "":
        rows.pop()
    if len(rows) != 22:
        errs.append("%d rows" % len(rows))
    for n, r in enumerate(rows):
        if len(r) != 40:
            errs.append("row %d has %d cols" % (n, len(r)))
        bad = set(r) - LEGEND
        if bad:
            errs.append("row %d bad chars %s" % (n, "".join(sorted(bad))))
    flat = "".join(rows)
    if flat.count("P") != 1:
        errs.append("%d starts" % flat.count("P"))
    if "E" not in flat and not any(l.startswith("boss:") for l in text[:i]):
        errs.append("no exit")
    return errs


bad = 0
for line in open(os.path.join(ROOT, "index.txt")):
    line = line.strip()
    if not line or line.startswith(";") or line.startswith("world"):
        continue
    e = check(os.path.join(ROOT, line))
    if e:
        bad += 1
        print(line, "; ".join(e))
print("lint: %d bad" % bad)
sys.exit(1 if bad else 0)
