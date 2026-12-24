import socket,subprocess,os,resource,time
import sys;P=sys.argv[1]
def run(js,host='a.example'):
    a,b=socket.socketpair()
    r0=resource.getrusage(resource.RUSAGE_CHILDREN)
    p=subprocess.Popen([P],stdin=b,stdout=b,env={});b.close()
    u=('https://%s/'%host).encode();j=js.encode()
    try: a.sendall(b'%d %d %d\n'%(len(j),len(u),len(host))+j+u+host.encode())
    except OSError: pass
    f=a.makefile('rwb');n=0;ans=None
    while True:
        l=f.readline()
        if not l: break
        if l[:1] in b'RE': ans=l[:40];break
        n+=1;f.write(b'10.1.2.3\n');f.flush()
    rc=p.wait();r=resource.getrusage(resource.RUSAGE_CHILDREN)
    return round((r.ru_utime+r.ru_stime-r0.ru_utime-r0.ru_stime)*1000,1),n,rc,ans
F='function FindProxyForURL(url,host){%s return "PROXY a:1";}'
print('empty',[run(F%'')[0] for _ in range(5)])
print('2000 isInNet of the host',run(F%''.join('if(isInNet(host,"192.%d.%d.0","255.255.255.0"))return "DIRECT";'%(i//250,i%250) for i in range(2000))))
print('20000 shExpMatch',run(F%''.join('if(shExpMatch(host,"*.h%d.example.net"))return "DIRECT";'%i for i in range(13000))))
print('1 MiB object',run('var h={'+','.join('"h%06d.example.net":1'%i for i in range(40000))+'};'+F%'if(h[host])return "DIRECT";'))
print('loop',run(F%'while(1);'))
