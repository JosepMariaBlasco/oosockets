# OCSP over HTTP on 8099, DNS on 127.0.0.1:5353 (UDP), an https:// proxy on 3129, an http:// one on 3128
import http.server,socket,ssl,struct,threading
R=open('server.ocsp','rb').read()
class H(http.server.BaseHTTPRequestHandler):
    def go(s):
        n=int(s.headers.get('Content-Length',0)); s.rfile.read(n)
        s.send_response(200); s.send_header('Content-Type','application/ocsp-response'); s.send_header('Content-Length',str(len(R))); s.end_headers(); s.wfile.write(R)
    do_GET=do_POST=go
    def log_message(*a): pass
threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1',8099),H).serve_forever,daemon=True).start()
def through(c,tls):
    import select
    try:
        q=b''
        if tls: c=X.wrap_socket(c,server_side=True)
        while not q.endswith(b'\r\n\r\n'): q+=c.recv(1)
        h,p=q.split()[1].decode().rsplit(':',1); o=socket.create_connection((h,int(p)))
        c.sendall(b'HTTP/1.1 200 OK\r\n\r\n')
        while True:
            r=[c] if tls and c.pending() else select.select([c,o],[],[])[0]
            for a,b in((c,o),(o,c)):
                if a in r:
                    d=a.recv(65536)
                    if not d: return
                    b.sendall(d)
    except (OSError,IndexError): pass
    finally: c.close()
def proxy(port,tls):
    s=socket.create_server(('127.0.0.1',port))
    while True: threading.Thread(target=through,args=(s.accept()[0],tls),daemon=True).start()
X=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); X.load_cert_chain('proxy.pem')
for a in (3129,True),(3128,False): threading.Thread(target=proxy,args=a,daemon=True).start()
def nm(x): return b''.join(bytes([len(p)])+p.encode() for p in x.split('.'))+b'\0'
def txt(t): return bytes([len(t)])+t.encode()
A={1:[socket.inet_aton('192.0.2.80')],15:[struct.pack('>H',20)+nm('mail2.example.com'),struct.pack('>H',10)+nm('mail.example.com')],16:[txt('v=spf1 -all')],12:[nm('host.example.com')],6:[nm('ns.example.com')+nm('admin.example.com')+struct.pack('>5I',1,2,3,4,5)],257:[b'\0\5issueletsencrypt.org']}
u=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); u.bind(('127.0.0.1',5353))
while True:
    q,a=u.recvfrom(2000); i=12
    while q[i]: i+=q[i]+1
    t=struct.unpack('>H',q[i+1:i+3])[0]; qs=q[12:i+5]; an=A.get(t,[])
    u.sendto(q[:2]+struct.pack('>5H',0x8580,1,len(an),0,0)+qs+b''.join(b'\xc0\x0c'+struct.pack('>HHIH',t,1,60,len(d))+d for d in an),a)
