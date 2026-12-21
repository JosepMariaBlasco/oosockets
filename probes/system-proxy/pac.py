# Serves proxy.pac on 127.0.0.1:18080 (/slow.pac after 5 s; /bad.pac is no script).
import http.server, time, sys
PAC = b'''function FindProxyForURL(url, host) {
  if (host == "direct.example") return "DIRECT";
  if (host == "two.example") return "PROXY a.example:1; SOCKS b.example:2; DIRECT";
  if (host == "socks5.example") return "SOCKS5 c.example:3";
  if (host == "https.example") return "HTTPS d.example:4";
  if (host == "lookup.example") return isResolvable("no-such.invalid") ? "PROXY yes:1" : "PROXY no:1";
  if (host == "url.example") return "PROXY " + url.length + ".len:1";
  return "PROXY pac.example:3128";
}'''
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        print("GET", self.path, self.headers.get("User-Agent"), flush=True)
        if self.path == "/slow.pac": time.sleep(5)
        b = b"this is ( no script" if self.path == "/bad.pac" else PAC
        if self.path == "/none.pac": self.send_response(404); self.end_headers(); return
        self.send_response(200); self.send_header("Content-Type", "application/x-ns-proxy-autoconfig")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 18080), H).serve_forever()
