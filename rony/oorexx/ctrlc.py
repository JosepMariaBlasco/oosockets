#!/usr/bin/env python3
"""ctrlc.py rounds: a real Ctrl-C (SIGINT; Windows: CTRL_C_EVENT in a console of its own) at a random moment, while a program without sockets
runs: does its CATCH HALT (SIGNAL ON HALT, CALL ON HALT) get it, or error 4.1?"""
import os, random, re, signal, subprocess, sys, time
WIN = os.name == "nt"
if WIN:
    import ctypes
    from ctypes import wintypes
    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    if "driver" not in sys.argv:
        with open("ctrlc-out.txt", "w") as f:
            p = subprocess.Popen([sys.executable, os.path.abspath(__file__), sys.argv[1], "driver"], stdout=f, stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NEW_CONSOLE)
            p.wait()
        print(open("ctrlc-out.txt").read()); sys.exit(0)
    H = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.DWORD)
    k32.SetConsoleCtrlHandler(None, False); keep = H(lambda t: True); k32.SetConsoleCtrlHandler(keep, True)
n = int(sys.argv[1]); random.seed(26)
def one(args):
    p = subprocess.Popen(["rexx"] + args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    for line in p.stdout:
        if line.strip() == "ready": break
    time.sleep(random.uniform(0.001, 0.09))
    if WIN: k32.GenerateConsoleCtrlEvent(0, 0)
    else: p.send_signal(signal.SIGINT)
    try: out, _ = p.communicate(timeout=8)
    except subprocess.TimeoutExpired: p.kill(); p.communicate(); return "HUNG"
    return out
for w in ("DateTime", "Difference", "File", "Set", "Properties", "Stream", "own method", "nothing of these"):
    h = f = 0; other = {}
    for i in range(n):
        o = one(["ctrlc.rex"] + w.split())
        if o.startswith("HALT"): h += 1
        elif o.startswith("4.1"): f += 1
        else: k = o.strip()[:80] or "nothing"; other[k] = other.get(k, 0) + 1
    print("%-17s %d Ctrl-C: %3d in CATCH HALT, %3d Error 4.1 %s" % (w, n, h, f, other or ""), flush=True)
for w in ("signal", "call", "catch in caller"):
    c = {}
    for i in range(n):
        o = "|".join(l for l in one(["ctrlc2.rex"] + w.split()).splitlines() if "*-*" not in l and l.strip())
        o = re.sub(r"line \d+", "line n", o)[:150]; c[o] = c.get(o, 0) + 1
    print(w + ":"); [print("   %3d %s" % (v, k)) for k, v in sorted(c.items(), key=lambda x: -x[1])[:4]]
