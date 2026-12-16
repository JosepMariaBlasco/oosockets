import socket,random,subprocess,sys,time
random.seed(24)
r=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); r.bind(("127.0.0.1",0)); r.settimeout(1)
hellos=[]
for g in ([],["-groups","X25519"]):
    p=subprocess.Popen([sys.argv[1]+"/bin/openssl","s_client","-dtls",*g,"-connect","127.0.0.1:%d"%r.getsockname()[1]],env={"LD_LIBRARY_PATH":sys.argv[1]+"/lib"},stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    f=[r.recv(3000)]
    r.settimeout(.2)
    try: f.append(r.recv(3000))
    except socket.timeout: pass
    p.kill(); p.wait(); r.settimeout(1); hellos.append(f)
print([len(x) for f in hellos for x in f])
n=ans=0
for i in range(6000):
    s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.settimeout(0); s.connect(("127.0.0.1",39556))
    sent=0
    for d in random.choice(hellos)*random.choice((1,1,2)):
        d=bytearray(d)
        for _ in range(random.choice((0,1,1,2,5))):
            k=random.random()
            if k<.6: d[random.randrange(len(d))]=random.randrange(256)
            elif k<.8 and len(d)>14: d[random.randrange(13,min(len(d),140))]=random.choice((0,255,254,252))
            elif len(d)>1: d=d[:random.randrange(1,len(d))]
        s.send(d); n+=1
    if i%20==0: time.sleep(.01)
    s.close()
print("sent",n)
