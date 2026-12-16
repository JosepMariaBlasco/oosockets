# relays 39571 -> 39557; before each of a client's datagrams, changed copies of it, from the same port and from others
import socket,random,threading
rnd=random.Random(5); f=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); f.bind(("127.0.0.1",39571)); b={}; n=0
def back(cl,s):
    while True:
        try: f.sendto(s.recv(70000),cl)
        except OSError: return
def mut(d):
    d=bytearray(d)
    for _ in range(rnd.choice((1,1,2,4))):
        k=rnd.random()
        if k<.5: d[rnd.randrange(len(d))]=rnd.randrange(256)
        elif k<.85: d[rnd.randrange(min(len(d),200))]=rnd.choice((0,1,255,44,41,43))
        elif len(d)>1: d=d[:rnd.randrange(1,len(d))]
    return d
import time; end=time.time()+110; f.settimeout(1)
while time.time()<end:
    try: d,cl=f.recvfrom(70000)
    except socket.timeout: continue
    if cl not in b:
        s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(("127.0.0.1",39557)); b[cl]=s
        threading.Thread(target=back,args=(cl,s),daemon=True).start()
    if d[0]==22:
        for _ in range(12):
            o=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); o.sendto(mut(d),("127.0.0.1",39557)); o.close(); n+=1
            if rnd.random()<.04: b[cl].send(mut(d))
    b[cl].send(d)
print("changed datagrams",n,flush=True)
