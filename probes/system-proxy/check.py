#!/usr/bin/env python3
"""check.py: Network~proxyFor against real settings of Windows or macOS, which
it changes and puts back (R11). For the CI's machines, not for yours: run with
rexx and oosockets.cls to be found. On macOS it uses sudo."""
import http.server, os, re, subprocess, sys, tempfile, threading, time

WIN = sys.platform == "win32"
here = os.path.dirname(os.path.abspath(__file__))
PAC = b"""function FindProxyForURL(url, host) {
  if (host == "direct.example") return "DIRECT";
  if (host == "two.example") return "SOCKS b.example:2; PROXY a.example:1; DIRECT";
  if (host == "tls.example") return "HTTPS c.example:3; PROXY d.example:4";
  if (host == "scheme.example") return "PROXY " + url.substring(0, url.indexOf(":")) + ".example:1";
  if (host == "url.example") return "PROXY n" + url.length + ".example:1";
  return "PROXY pac.example:3128";
}"""
hits = []

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        hits.append(self.path)
        if "slow" in self.path: time.sleep(6)
        body = b"this is ( no script" if "bad" in self.path else PAC
        try:
            self.send_response(404 if "none" in self.path else 200)
            self.send_header("Content-Type", "application/x-ns-proxy-autoconfig")
            self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
        except OSError: pass
    def log_message(self, *a): pass

def serve(port):
    s = http.server.ThreadingHTTPServer(("127.0.0.1", port), H)
    threading.Thread(target=s.serve_forever, daemon=True).start()

serve(18080)
P = "http://127.0.0.1:18080/"
env = {k: v for k, v in os.environ.items() if not k.lower().endswith("_proxy") and k != "OOSOCKETS_TEST_SYSTEM_PROXY"}
bad = 0

def ask(target, timeout="", discovery="1", all=False):
    t = time.time()
    r = subprocess.run(["rexx", os.path.join(here, "ask.rex"), target, timeout or "-", discovery] + (["all"] if all else []), env=env, capture_output=True, text=True, timeout=90)
    return r.stdout.strip() + r.stderr.strip(), time.time() - t

def check(what, target, want, timeout="", discovery="1", within=None, all=False):
    global bad
    got, t = ask(target, timeout, discovery, all)
    ok = (want is None or got == want) and (within is None or t < within)
    bad += not ok
    print(f"{'ok ' if ok else 'BAD'} {what}: {target} -> {got}" + ("" if ok else f" (not {want})") + f" {t:.1f} s", flush=True)

if WIN:
    import winreg
    K = winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Internet Settings", 0, winreg.KEY_ALL_ACCESS)
    NAMES = {"ProxyServer": winreg.REG_SZ, "ProxyEnable": winreg.REG_DWORD, "ProxyOverride": winreg.REG_SZ, "AutoConfigURL": winreg.REG_SZ}
    def settings(**new):
        new.setdefault("ProxyEnable", 0)             # without the value, Windows does not see a script
        for n, kind in NAMES.items():
            try: winreg.DeleteValue(K, n)
            except OSError: pass
            if n in new: winreg.SetValueEx(K, n, 0, kind, new[n])
    def script(url): settings(**({"AutoConfigURL": url} if url else {}))
    def proxies(): settings(ProxyEnable=1, ProxyServer="http=a.example:1;https=b.example:2;ftp=f.example:4;socks=c.example:3", ProxyOverride="*.local;10.*;<local>")
    def socks(): settings(ProxyEnable=1, ProxyServer="socks=c.example:3")
    def clear(): settings()
    def ftp(): pass
else:
    names = subprocess.run(["networksetup", "-listnetworkserviceorder"], capture_output=True, text=True).stdout
    dev = re.search(r"interface: (\S+)", subprocess.run(["route", "-n", "get", "default"], capture_output=True, text=True).stdout).group(1)
    SERVICE = re.search(r"\(\d+\) (.*)\n\(Hardware Port: .*, Device: " + dev + r"\)", names).group(1)
    def ns(option, *a): subprocess.run(["sudo", "networksetup", "-" + option, SERVICE, *a], check=True, stdout=subprocess.DEVNULL)
    def clear():
        for o in "setwebproxystate", "setsecurewebproxystate", "setsocksfirewallproxystate", "setautoproxystate", "setproxyautodiscovery": ns(o, "off")
        time.sleep(1)
    def script(url):
        clear()
        if url: ns("setautoproxyurl", url)
        time.sleep(1)
    def proxies():
        clear(); ns("setwebproxy", "a.example", "1"); ns("setsecurewebproxy", "b.example", "2"); ns("setproxybypassdomains", "*.local", "10.0.0.0/8", "plain"); time.sleep(1)
    def ftp():                                     # networksetup has no FTP proxy any more (macOS 15); lasts until the next change
        key = "State:/Network/Global/Proxies"
        subprocess.run(["sudo", "scutil"], input=f"get {key}\nd.add FTPEnable # 1\nd.add FTPProxy f.example\nd.add FTPPort # 4\nset {key}\nquit\n", text=True, check=True)
        time.sleep(1)
        print(subprocess.run(["scutil", "--proxy"], capture_output=True, text=True).stdout)
    def socks(): clear(); ns("setsocksfirewallproxy", "c.example", "3"); time.sleep(1)

try:
    clear()
    check("nothing set, no discovery", "a.example", "none", discovery="0", within=5)
    check("nothing set, as the system does", "a.example", "none", within=30)
    proxies()
    check("proxies", "a.example", "http://b.example:2/", discovery="0")
    check("proxies", "http://a.example/x?y", "http://a.example:1/", discovery="0")
    check("proxies", "wss://a.example", "http://b.example:2/", discovery="0")
    if not WIN: check("no FTP proxy", "ftp://a.example", "http://b.example:2/", discovery="0")
    ftp()
    for u in "ftp", "ftps": check("the FTP proxy", u + "://a.example/x", "http://f.example:4/", discovery="0")
    check("the FTP proxy's exceptions", "ftp://x.local", "none", discovery="0")
    check("proxies, FTP's too", "a.example", "http://b.example:2/", discovery="0")
    for h in "x.local", "10.1.2.3", "plain", "localhost": check("exceptions", h, "none", discovery="0")
    socks()
    # Windows' socks= is SOCKS4, macOS's own SOCKS proxy SOCKS5 (as Chromium)
    check("SOCKS", "a.example", "socks4://c.example:3" if WIN else "socks5h://c.example:3", discovery="0")
    script(P + "proxy.pac")
    for d in "0", "1":
        check("a script, discovery " + d, "a.example", "http://pac.example:3128/", discovery=d, within=30)
    check("a script", "direct.example", "none", discovery="0")
    # a script's SOCKS is SOCKS4, as the browsers take it
    check("a script", "two.example", "socks4://b.example:2", discovery="0")
    check("a script, all", "two.example", "socks4://b.example:2 http://a.example:1/ none", discovery="0", all=True)
    # macOS's CFNetwork leaves a script's HTTPS proxies out (measured, v64)
    tls = "https://c.example:3/ " if WIN else ""
    check("a script, all", "tls.example", tls + "http://d.example:4/", discovery="0", all=True)
    check("a script", "tls.example", "https://c.example:3/" if WIN else "http://d.example:4/", discovery="0")
    check("a script sees no path", "https://url.example/secret?x", "http://n20.example:1/", discovery="0")
    check("a script", "http://a.example:81", "http://pac.example:3128/", discovery="0")
    for u in "http", "https", "ftp": check("the scheme a script sees", u + "://scheme.example", None, discovery="0")
    check("a script and this machine", "localhost", "none", discovery="0")
    for s in "bad.pac", "none.pac":
        script(P + s); check(s, "a.example", "none", discovery="0", within=15)
    script(P + "slow.pac"); check("slow, 2 s given", "a.example", "none", "2", "0", within=5)
    script("http://192.0.2.1/x.pac"); check("nobody there, 2 s given", "a.example", "none", "2", "0", within=5)
    if not WIN:                                    # a network that has one: http://wpad/wpad.dat
        subprocess.run("echo '127.0.0.1 wpad' | sudo tee -a /etc/hosts > /dev/null; sudo dscacheutil -flushcache", shell=True)
        r = subprocess.Popen(["sudo", sys.executable, "-c", "import socketserver,socket,threading\n"
            "class F(socketserver.BaseRequestHandler):\n def handle(s):\n  d=s.request.recv(4096); u=socket.create_connection(('127.0.0.1',18080)); u.sendall(d)\n"
            "  while 1:\n   b=u.recv(4096)\n   if not b: break\n   s.request.sendall(b)\n"
            "socketserver.ThreadingTCPServer.allow_reuse_address=True\nsocketserver.ThreadingTCPServer(('127.0.0.1',80),F).serve_forever()"])
        clear(); ns("setproxyautodiscovery", "on"); time.sleep(3)
        check("discovery off, for the program", "a.example", "none", discovery="0", within=5)
        check("discovery", "a.example", "http://pac.example:3128/", within=30)
        subprocess.run(["sudo", "kill", str(r.pid)])
    else:                                          # the machine's own settings, a service's
        clear(); subprocess.run(["netsh", "winhttp", "set", "proxy", "m.example:8080", "*.corp;<local>"], stdout=subprocess.DEVNULL)
        check("the machine's", "a.example", "http://m.example:8080/", discovery="0")
        check("the machine's", "x.corp", "none", discovery="0")
        subprocess.run(["netsh", "winhttp", "reset", "proxy"], stdout=subprocess.DEVNULL)
finally:
    clear()
print("asked of the server:", hits)
print("bad:", bad)
sys.exit(bad > 0)
