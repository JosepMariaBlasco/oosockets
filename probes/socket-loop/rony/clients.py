import socket,struct,sys,time,random,ssl
port=int(open('port.txt').read()); kind=sys.argv[1]; tls=len(sys.argv)>2
def conn():
    s=socket.create_connection(('127.0.0.1',port))
    if tls:
        c=ssl.create_default_context(cafile='server-cert.pem'); s=c.wrap_socket(s,server_hostname='localhost')
    return s
def readall(s,slow=0):
    s.settimeout(6); n=0; end='?'
    try:
        while True:
            x=s.recv(65536)
            if not x: end='end'; break
            n+=len(x)
            if n>=3000002 and kind!='close' and kind!='half': end='all'; break
            if slow: time.sleep(slow)
    except Exception as e: end=type(e).__name__
    return n,end
if kind=='half':        # says all it has to say, closes its sending side, waits for the answer
    s=conn(); s.sendall(b'please\n'); 
    if tls: s.shutdown(socket.SHUT_WR) if False else None
    else: s.shutdown(socket.SHUT_WR)
    print('half closed:',readall(s,0.002))
elif kind=='close': s=conn(); s.sendall(b'please\n'); print('answer, then close:',readall(s,0.002))
elif kind=='resets':
    n=0
    for i in range(40):
        try:
            s=conn(); s.setsockopt(socket.SOL_SOCKET,socket.SO_LINGER,struct.pack('ii',1,0)); s.sendall(b'please\n'); time.sleep(random.random()*0.01); s.close(); n+=1
        except Exception as e: print(type(e).__name__,'at',i); break
    print(n,'clients left with a reset')
elif kind=='good': s=conn(); s.sendall(b'please\n'); print('a good client:',readall(s))
