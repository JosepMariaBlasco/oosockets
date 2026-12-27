#!/usr/bin/env python3
# plain.py host port...: the same proxies without ooSockets. UDP ASSOCIATE and BIND, asked with 0.0.0.0, with :: and with the client's own
# address: what does each proxy answer, and does a datagram (a connection) come through?
import socket,struct,sys,threading
def recvn(s,n):
    b=b''
    while len(b)<n:
        x=s.recv(n-len(b))
        if not x: raise EOFError('closed')
        b+=x
    return b
def reply(s):
    h=recvn(s,4)
    if h[1]!=0: return 'refused, %d'%h[1],None,None
    a=recvn(s,{1:4,4:16}[h[3]]); p=struct.unpack('!H',recvn(s,2))[0]
    return None,socket.inet_ntop(socket.AF_INET if h[3]==1 else socket.AF_INET6,a),p
def ask(host,port,cmd,addr,aport):
    s=socket.create_connection((host,port),5); s.settimeout(3); s.sendall(b'\5\1\0'); recvn(s,2)
    six=':' in addr
    s.sendall(b'\5'+bytes([cmd])+b'\0'+(b'\4' if six else b'\1')+socket.inet_pton(socket.AF_INET6 if six else socket.AF_INET,addr)+struct.pack('!H',aport))
    return (s,)+reply(s)
def echo(fam,at):
    u=socket.socket(fam,socket.SOCK_DGRAM); u.bind((at,0))
    def run():
        while True:
            d,a=u.recvfrom(70000); u.sendto(d,a)
    threading.Thread(target=run,daemon=True).start(); return u.getsockname()[1]
e4=echo(socket.AF_INET,"127.0.0.1")
try: e6=echo(socket.AF_INET6,"::1")
except OSError: e6=9
for host,port in zip(sys.argv[1::2],map(int,sys.argv[2::2])):
    fam=socket.AF_INET6 if ':' in host else socket.AF_INET
    print('[%s]:%d'%(host,port))
    for name in ('0.0.0.0','::','own'):
        try:
            u=socket.socket(fam,socket.SOCK_DGRAM); u.bind((host,0)); u.settimeout(1.5); own=u.getsockname()
            s,no,a,p=ask(host,port,3,host if name=='own' else name,own[1] if name=='own' else 0)
            if no: print('   UDP  asked with %-8s %s'%(name,no)); continue
            to=(host if a in('0.0.0.0','::') else a,p); r=[]
            for at,ep in (('127.0.0.1',e4),('::1',e6)):
                six=':' in at
                try:
                    u.sendto(b'\0\0\0'+(b'\4' if six else b'\1')+socket.inet_pton(socket.AF_INET6 if six else socket.AF_INET,at)+struct.pack('!H',ep)+b'hello',to)
                    d,_=u.recvfrom(70000); r.append(at+(' ok' if d.endswith(b'hello') else ' other'))
                except Exception as x: r.append(at+' '+type(x).__name__)
            print('   UDP  asked with %-8s answer %s %d; %s'%(name,a,p,', '.join(r))); s.close()
        except Exception as x: print('   UDP  asked with %-8s %s %s'%(name,type(x).__name__,x))
    for name in ('0.0.0.0','::'):
        try:
            s,no,a,p=ask(host,port,2,name,0)
            if no: print('   BIND asked with %-8s %s'%(name,no)); continue
            r=[]
            for at in ('127.0.0.1','::1'):
                try: c=socket.create_connection((at,p),1.5); r.append(at+' connects'); c.close(); break
                except Exception as x: r.append(at+' '+type(x).__name__)
            print('   BIND asked with %-8s answer %s; %s'%(name,a,', '.join(r))); s.close()
        except Exception as x: print('   BIND asked with %-8s %s %s'%(name,type(x).__name__,x))
