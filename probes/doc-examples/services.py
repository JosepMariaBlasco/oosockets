# OCSP over HTTP on 8099, DNS on 127.0.0.1:5353 (UDP), an https:// proxy on 3129, an http:// one on 3128, a SOCKS5 one (CONNECT, BIND, UDP ASSOCIATE; no authentication; SOCKS4a too, CONNECT only) on 1080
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
def exact(c,n):
    q=b''
    while len(q)<n:
        d=c.recv(n-len(q))
        if not d: raise OSError
        q+=d
    return q
def addr(b): return b'\5\0\0\1'+socket.inet_aton(b[0])+struct.pack('>H',b[1])
def pipe(a,b):
    import select
    while True:
        for x,y in((a,b),(b,a)):
            if x in select.select([a,b],[],[])[0]:
                d=x.recv(65536)
                if not d: return
                y.sendall(d)
def socks(c):
    import select
    try:
        h=exact(c,2)
        if h[0]==4:                                  # SOCKS4a's CONNECT: the port, 0.0.0.1, the user, the name
            p=exact(c,6); f=[b'',b'']
            for i in 0,1:
                while not f[i].endswith(b'\0'): f[i]+=exact(c,1)
            o=socket.create_connection((f[1][:-1].decode(),struct.unpack('>H',p[:2])[0])); c.sendall(b'\0\x5a'+bytes(6)); pipe(c,o); o.close(); return
        exact(c,h[1]); c.sendall(b'\5\0'); h=exact(c,4)
        w=exact(c,exact(c,1)[0] if h[3]==3 else 4 if h[3]==1 else 16); p=struct.unpack('>H',exact(c,2))[0]
        if h[1]==1:
            o=socket.create_connection((w.decode() if h[3]==3 else socket.inet_ntoa(w),p)); c.sendall(addr(o.getsockname())); pipe(c,o); o.close(); return
        if h[1]==2:
            l=socket.create_server(('127.0.0.1',11080)); c.sendall(addr(l.getsockname())); o,b=l.accept(); l.close(); c.sendall(addr(b)); pipe(c,o); o.close(); return
        u=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); u.bind(('127.0.0.1',0)); o=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); o.bind(('127.0.0.1',0)); c.sendall(addr(u.getsockname())); me=None
        while True:
            r=select.select([c,u,o],[],[])[0]
            if c in r and not c.recv(99): return
            if u in r:
                q,me=u.recvfrom(65535); n=q[4]+1 if q[3]==3 else 4; w=q[5:4+n].decode() if q[3]==3 else socket.inet_ntoa(q[4:8])
                o.sendto(q[6+n:],(w,struct.unpack('>H',q[4+n:6+n])[0]))
            if o in r:
                q,b=o.recvfrom(65535); u.sendto(b'\0\0\0'+addr(b)[3:]+q,me)
    except OSError: pass
    finally: c.close()
def socksproxy():
    s=socket.create_server(('127.0.0.1',1080))
    while True: threading.Thread(target=socks,args=(s.accept()[0],),daemon=True).start()
threading.Thread(target=socksproxy,daemon=True).start()
# a TLS server that gives sessions (ooSockets' own give none): exaSocketsResumption
W=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); W.load_cert_chain('www.pem')
def web(c):
    try:
        t=W.wrap_socket(c,server_side=True); q=b''
        while b'\r\n\r\n' not in q:
            d=t.recv(2000)
            if not d: break
            q+=d
        t.sendall(b'HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n'); t.unwrap()
    except OSError: pass
    finally: c.close()
def webserver():
    s=socket.create_server(('127.0.0.1',18445))
    while True: threading.Thread(target=web,args=(s.accept()[0],),daemon=True).start()
threading.Thread(target=webserver,daemon=True).start()
def nm(x): return b''.join(bytes([len(p)])+p.encode() for p in x.split('.'))+b'\0'
def txt(t): return bytes([len(t)])+t.encode()
A={1:[socket.inet_aton('192.0.2.80')],15:[struct.pack('>H',20)+nm('mail2.example.com'),struct.pack('>H',10)+nm('mail.example.com')],16:[txt('v=spf1 -all')],12:[nm('host.example.com')],6:[nm('ns.example.com')+nm('admin.example.com')+struct.pack('>5I',1,2,3,4,5)],257:[b'\0\5issueletsencrypt.org']}
u=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); u.bind(('127.0.0.1',5353))
while True:
    q,a=u.recvfrom(2000); i=12
    while q[i]: i+=q[i]+1
    t=struct.unpack('>H',q[i+1:i+3])[0]; qs=q[12:i+5]; an=A.get(t,[])
    u.sendto(q[:2]+struct.pack('>5H',0x8580,1,len(an),0,0)+qs+b''.join(b'\xc0\x0c'+struct.pack('>HHIH',t,1,60,len(d))+d for d in an),a)
