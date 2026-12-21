# compare.py URLS OURS NODES: what URL accepts must have the same host and
# port for Node's URL and for Python's urlsplit.
import sys, ipaddress
from urllib.parse import urlsplit
D = {"http": 80, "https": 443, "ws": 80}
def norm(h):
    try: return str(ipaddress.ip_address(h).packed)
    except ValueError: return h.lower()
r = [open(f, encoding="utf-8").read().split("\n")[:-1] for f in sys.argv[1:4]]
assert len(r[0]) == len(r[1]) == len(r[2]), [len(x) for x in r]
n = bad = 0
for s, o, w in zip(*r):
    if o == "-": continue
    n += 1
    h, p, same = o.split("\t"); why = []
    if same != "1": why.append("does not write itself")
    if w == "-": why.append("Node refuses it")
    elif norm(w.split("\t")[0]) != norm(h) or w.split("\t")[1] != p: why.append("Node: " + w)
    try:
        u = urlsplit(s); ph = u.hostname or ""; pp = u.port or D[u.scheme]
        if ph.isascii() and (norm(ph) != norm(h) or str(pp) != p): why.append(f"Python: {ph} {pp}")
    except ValueError as e:
        # a user such as "a\u2100" ("a/c" once normalized): refused, not read otherwise
        if "NFKC" not in str(e): why.append(f"Python refuses it: {e}")
    if why: bad += 1; print(repr(s), "=>", h, p, "|", "; ".join(why)) if bad <= 25 else None
print(len(r[0]), "URLs,", n, "accepted,", bad, "read otherwise by another")
sys.exit(bad > 0)
