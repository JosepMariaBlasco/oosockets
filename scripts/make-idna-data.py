#!/usr/bin/env python3
"""Makes src/idna_data.h, the Unicode data of src/idna.h (internationalized
host names), from Unicode's own files.

  scripts/make-idna-data.py [directory with the files, downloaded if not there]

Run it again when there is a new version of Unicode, then
probes/idna/run.sh, which checks src/idna.h against Unicode's own tests.
"""
import os
import re
import sys
import urllib.request

here = os.path.dirname(os.path.abspath(__file__))
where = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "build-idna")
os.makedirs(where, exist_ok=True)


def lines(name, url):
    path = os.path.join(where, name)
    if not os.path.exists(path):
        with urllib.request.urlopen(url, timeout=120) as r:
            body = r.read()
        with open(path, "wb") as f:
            f.write(body)
    with open(path, encoding="utf-8") as f:
        return f.read().split("\n")


def fields(text):
    for l in text:
        l = l.split("#")[0].strip()
        if l:
            yield [x.strip() for x in l.split(";")]


def span(s):
    a = s.split("..")
    return int(a[0], 16), int(a[-1], 16)


idna = "https://www.unicode.org/Public/idna/latest/"
table = lines("IdnaMappingTable.txt", idna + "IdnaMappingTable.txt")
version = [re.match(r"# Version: ([0-9.]+)", l) for l in table]
version = [m.group(1) for m in version if m][0]
ucd = "https://www.unicode.org/Public/%s/ucd/" % version
lines("IdnaTestV2.txt", idna + "IdnaTestV2.txt")                    # for the probe
lines("NormalizationTest.txt", ucd + "NormalizationTest.txt")
data = lines("UnicodeData.txt", ucd + "UnicodeData.txt")
excl = lines("CompositionExclusions.txt", ucd + "CompositionExclusions.txt")
joining = lines("DerivedJoiningType.txt", ucd + "extracted/DerivedJoiningType.txt")
bidi = lines("DerivedBidiClass.txt", ucd + "extracted/DerivedBidiClass.txt")

# The mapping. A run is (first character, what, a, b): what 0 valid,
# 1 ignored, 2 disallowed, 3 mapped to one character at a distance of a,
# 4 mapped to the b characters at a in the pool.
runs, pool, at = [], [], {}


def run(first, what, a=0, b=0):
    if not runs or runs[-1][1:] != (what, a, b) or what == 4:
        runs.append((first, what, a, b))


expected = 0
for f in fields(table):
    lo, hi = span(f[0])
    assert lo == expected, hex(lo)
    expected = hi + 1
    if f[1] in ("valid", "deviation"):         # non-transitional processing
        run(lo, 0)
    elif f[1] == "ignored":
        run(lo, 1)
    elif f[1] == "disallowed":
        run(lo, 2)
    else:
        assert f[1] == "mapped", f
        to = [int(x, 16) for x in f[2].split()]
        for c in range(lo, hi + 1):
            if len(to) == 1:
                run(c, 3, to[0] - c)
            else:
                if tuple(to) not in at:
                    at[tuple(to)] = len(pool)
                    pool.extend(to)
                run(c, 4, at[tuple(to)], len(to))
assert expected == 0x110000

# Canonical decompositions (one step), combining classes, marks.
ccc, marks, decomp = {}, [], []
first = None
for l in data:
    f = l.split(";")
    if len(f) < 6:
        continue
    c = int(f[0], 16)
    if int(f[3]):
        ccc[c] = int(f[3])
    if f[2][0] == "M":
        assert not f[1].endswith("First>")
        marks.append(c)
    if f[5] and not f[5].startswith("<"):
        decomp.append((c, [int(x, 16) for x in f[5].split()]))
excluded = {int(f[0], 16) for f in fields(excl)}
pairs = []
for c, d in decomp:
    composes = len(d) == 2 and c not in excluded and c not in ccc and d[0] not in ccc
    pairs.append((c, d[0], d[1] if len(d) == 2 else 0, 1 if composes else 0))


def ranges(items):
    """(first, last, value) of a sorted list of (character, value)."""
    out = []
    for c, v in items:
        if out and out[-1][1] == c - 1 and out[-1][2] == v:
            out[-1][1] = c
        else:
            out.append([c, c, v])
    return out


cccs = ranges(sorted(ccc.items()))
markr = ranges([(c, 1) for c in sorted(marks)])
B = {"L": 1, "R": 2, "AL": 3, "AN": 4, "EN": 5, "ES": 6, "CS": 7, "ET": 8, "ON": 9, "BN": 10, "NSM": 11}
J = {"L": 1, "R": 2, "D": 3, "T": 4}


def prop(text, values):
    r = []
    for f in fields(text):
        if f[1] in values:
            lo, hi = span(f[0])
            r.append([lo, hi, values[f[1]]])
    r.sort()
    out = []
    for x in r:
        if out and out[-1][1] + 1 == x[0] and out[-1][2] == x[2]:
            out[-1][1] = x[1]
        else:
            out.append(x)
    return out


bidir, joinr = prop(bidi, B), prop(joining, J)


def table_of(name, kind, rows, per):
    out = ["static const %s %s[] =" % (kind, name), "{"]
    cells = ["{%s}" % ",".join(str(v) if v < 1000 and v > -1000 or i and kind == "IdnaRun" else "0x%x" % v
                               for i, v in enumerate(r)) for r in rows]
    for i in range(0, len(cells), per):
        out.append("    " + ",".join(cells[i:i + per]) + ",")
    return out + ["};", ""]


o = """/*----------------------------------------------------------------------------*/
/* The Unicode data of idna.h: UTS #46's mapping, canonical decompositions    */
/* and combining classes, marks, bidirectional classes and joining types.     */
/*                                                                            */
/* Made by scripts/make-idna-data.py of https://github.com/JosepMariaBlasco/  */
/* oosockets from Unicode @V@'s files. Do not edit it.                       */
/*                                                                            */
/* Data Files: Copyright (c) 1991-2026 Unicode, Inc. Used under the Unicode   */
/* License V3, https://www.unicode.org/license.txt: permission is granted,    */
/* free of charge, to any person obtaining a copy of the data files to deal   */
/* in them without restriction, provided that this copyright and permission   */
/* notice appear with all copies. They are provided "as is", without warranty */
/* of any kind.                                                               */
/*----------------------------------------------------------------------------*/

#ifndef OOSOCKETS_IDNA_DATA_H
#define OOSOCKETS_IDNA_DATA_H

#define IDNA_UNICODE "@V@"

// From first to the next run's: what 0 valid, 1 ignored, 2 disallowed,
// 3 mapped to the character a away, 4 mapped to the b characters of
// idnaPool at a.
struct IdnaRun { uint32_t first; uint8_t what; int32_t a; uint8_t b; };
// From first to last, both included.
struct IdnaRange { uint32_t first, last; uint8_t value; };
// c is a and b (0, none); composes: and a and b make c.
struct IdnaPair { uint32_t c, a, b; uint8_t composes; };
""".replace("@V@", version).replace("files. Do not edit it.                       */", "files. Do not edit it.".ljust(0) + " " * max(0, 80 - len("/* oosockets from Unicode %s's files. Do not edit it." % version) - 2) + "*/").split("\n")
o += table_of("idnaRuns", "IdnaRun", runs, 6)
o += ["static const uint32_t idnaPool[] =", "{"]
for i in range(0, len(pool), 14):
    o.append("    " + ",".join("0x%x" % c for c in pool[i:i + 14]) + ",")
o += ["};", ""]
o += table_of("idnaPairs", "IdnaPair", pairs, 5)
o += ["// Canonical combining classes other than 0."] + table_of("idnaCcc", "IdnaRange", cccs, 6)
o += ["// General category M."] + table_of("idnaMarks", "IdnaRange", markr, 6)
o += ["// " + ", ".join("%d %s" % (v, k) for k, v in B.items()) + "."] + table_of("idnaBidi", "IdnaRange", bidir, 6)
o += ["// " + ", ".join("%d %s" % (v, k) for k, v in J.items()) + "."] + table_of("idnaJoining", "IdnaRange", joinr, 6)
o += ["#endif", ""]
dest = os.path.join(here, "..", "src", "idna_data.h")
with open(dest, "w", newline="\n") as f:
    f.write("\n".join(o))
print("Unicode %s: %d runs, %d in the pool, %d pairs, %d+%d+%d+%d ranges; %d bytes" % (
    version, len(runs), len(pool), len(pairs), len(cccs), len(markr), len(bidir), len(joinr), os.path.getsize(dest)))
