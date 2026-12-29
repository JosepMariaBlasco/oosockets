# server.py port: script servers with habits
import http.server, socketserver, sys, time, gzip, threading
OK = b'function FindProxyForURL(url, host) { return "PROXY p:300"; }\n'
seen = []
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def send(self, body, code=200, **h):
        self.send_response(code)
        for k, v in h.items(): self.send_header(k.replace("_", "-"), v)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        p = self.path.split("?")[0]; seen.append(p)
        if p == "/fresh.pac": self.send(OK, Content_Type="application/x-ns-proxy-autoconfig")
        elif p == "/hotel": self.send(b"<html><body>Welcome! Room number and name, please.</body></html>")
        elif p == "/hotel-redirect": self.send(b"", 302, Location="/hotel")
        elif p == "/hotel-names-it": self.send(b"<html>... FindProxyForURL is not available here ...</html>")
        elif p == "/404": self.send(b"function FindProxyForURL() {}", 404)
        elif p == "/500": self.send(b"broken", 500)
        elif p == "/moved": self.send(b"", 301, Location="/fresh.pac")
        elif p == "/round": self.send(b"", 302, Location="/round")
        elif p == "/away": self.send(b"", 302, Location="file:///etc/passwd")
        elif p == "/big": self.send(OK + b"// " + b"x" * 1048576 + b"\n")
        elif p == "/big-ok": self.send(OK + b"// " + b"x" * 1048000 + b"\n")
        elif p == "/utf16": self.send(OK.decode().encode("utf-16"))
        elif p == "/gzip": self.send(gzip.compress(OK), Content_Encoding="gzip")
        elif p == "/latin": self.send('// M\u00fcnchen\n'.encode("latin1") + OK)
        elif p == "/chunked":
            self.send_response(200); self.send_header("Transfer-Encoding", "chunked"); self.end_headers()
            for i in range(0, len(OK), 7): self.wfile.write(b"%x\r\n%s\r\n" % (len(OK[i:i+7]), OK[i:i+7]))
            self.wfile.write(b"0\r\n\r\n")
        elif p == "/short": self.send_response(200); self.send_header("Content-Length", "500"); self.end_headers(); self.wfile.write(OK); self.close_connection = True
        elif p == "/drip":
            self.send_response(200); self.send_header("Content-Length", "100000"); self.end_headers()
            try:
                for i in range(100): self.wfile.write(b" "); self.wfile.flush(); time.sleep(0.5)
            except OSError: pass
        elif p == "/wrong": self.send(b"function FindProxyForURL(url, host) { while (true) { } }")
        elif p == "/count": self.send(str(len(seen)).encode())
        else: self.send(b"no", 404)
class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True; request_queue_size = 100
S(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
