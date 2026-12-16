import socket,sys,random,threading
def relay(port,mode,seed):
    rnd=random.Random(seed); f=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); f.bind(("127.0.0.1",port)); b={}
    n={"s":0}
    def back(cl,s):
        while True:
            d=s.recv(70000)
            n["s"]+=1
            k=1
            if mode=="dup": k=2
            if mode=="losehrr" and n["s"]%1000==1 and cl not in seen: seen.add(cl); continue
            if mode=="loss": k=0 if rnd.random()<.15 else 1
            for _ in range(k): f.sendto(d,cl)
    seen=set()
    while True:
        d,cl=f.recvfrom(70000)
        if cl not in b:
            s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(("127.0.0.1",39557)); b[cl]=s; n["s"]=0
            threading.Thread(target=back,args=(cl,s),daemon=True).start()
        k={"dup":2}.get(mode,1)
        if mode=="loss" and rnd.random()<.15: k=0
        for _ in range(k): b[cl].send(d)
for p,m in ((39561,"dup"),(39562,"losehrr"),(39563,"loss")): threading.Thread(target=relay,args=(p,m,7),daemon=True).start()
import time; time.sleep(170)
