import socket,sys,time,threading
port=int(open('port.txt').read()); kind=sys.argv[1]
def conn(t=4):
    s=socket.socket(); s.settimeout(t); s.connect(('127.0.0.1',port)); return s
if kind in('lazyhalf','lazy'):   # asks for 3 MB, takes nothing (closes its sending side, or not); another client asks meanwhile
    a=socket.socket(); a.setsockopt(socket.SOL_SOCKET,socket.SO_RCVBUF,4096); a.connect(('127.0.0.1',port)); a.sendall(b'please\n')
    if kind=='lazyhalf': a.shutdown(socket.SHUT_WR)
    time.sleep(0.5); t=time.time()
    try:
        b=conn(8); b.sendall(b'please\n'); x=b.recv(100); print(kind+': another client got its first bytes after %.2f s'%(time.time()-t))
    except Exception as e: print(kind+': another client got NOTHING in %.1f s (%s)'%(time.time()-t,type(e).__name__))
    time.sleep(1); n=0; a.settimeout(3)
    try:
        while True:
            y=a.recv(65536)
            if not y: break
            n+=len(y)
    except Exception as e: print('  ',type(e).__name__)
    print('   the lazy one got',n,'of 3000002')
elif kind=='many':
    l=[]
    for i in range(80):
        try: l.append(conn(1))
        except Exception as e: break
    print(len(l),'connections opened'); time.sleep(1)
    for s in l: s.close()
    time.sleep(0.5)
    try: b=conn(3); b.sendall(b'please\n'); print('   afterwards a new client got',len(b.recv(100)),'bytes')
    except Exception as e: print('   afterwards a new client got NOTHING:',type(e).__name__)
