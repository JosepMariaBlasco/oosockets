# the most memory that the program had (its footprint, looked at every 2 ms, as the library would), by script
import ctypes, socket, subprocess, sys, time
lib = ctypes.CDLL("/usr/lib/libproc.dylib")
def footprint(pid):                       # rusage_info_v2: uuid, then ri_phys_footprint is the 8th uint64
    b = (ctypes.c_uint64 * 64)()
    return b[9] if lib.proc_pid_rusage(pid, 2, ctypes.byref(b)) == 0 else 0
F = "function FindProxyForURL(u,h){%s return 'DIRECT';}"
big = "var h={" + ",".join('"h%06d.example.net":1' % i for i in range(40000)) + "};" + F % "if(h[h])return 'x';"
for name, s in [("empty", F % ""), ("1 MiB table", big), ("arrays", "var a=[];while(1)a.push(new Array(1e4).join('x')+a.length)"), ("objects", "var a=[];while(1)a.push({x:a.length})"),
                ("doubling", "var s='x';while(1)s+=s"), ("caught", "var a=[];while(1)try{while(1)a.push(new Array(1e4).join('x')+a.length)}catch(e){a=[]}"), ("loop", "while(1);")]:
    for k in range(3):
        a, b = socket.socketpair()
        p = subprocess.Popen([sys.argv[1]], stdin=b, stdout=b, env={}); b.close()
        a.sendall(b"%d 1 1\n" % len(s) + s.encode() + b"uh"); a.settimeout(0.002); top = looks = 0; said = b""
        while True:
            top = max(top, footprint(p.pid)); looks += 1
            try:
                d = a.recv(4096)
                if not d: break
                said += d
            except socket.timeout: pass
        print("%-12s %6.1f MB, %d looks, ended %d, %s" % (name, top / 1048576, looks, p.wait(), said[:40]))
