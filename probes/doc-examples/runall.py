# Runs every Rexx example of the chapter, taken from its XML (see README.md).
import re,html,subprocess,os,sys,time
s=open(os.environ['CHAPTER']).read()
ex=re.findall(r'<example id="exa([^"]+)"><title>(.*?)</title>\n<programlisting([^>]*)>\n(.*?)</programlisting>',s,re.S)
assert len(ex)==s.count('<example')
DNS='.Network~nameServers = .array~of("127.0.0.1 5353")\n'
CL='s = .TCPSocket~new("localhost", 8888)\n'
BG=lambda prog:('BG',prog)
srvclient='''call SysSleep .7
c = .TCPSocket~new("localhost", PORT); c~lineOut("hi"); c~close
::requires "oosockets.cls"'''
def tc(port,body): return f'call SysSleep .7\nc = .TCPSocket~new("localhost", {port})\n{body}\n::requires "oosockets.cls"\n'
def tl(port,body,o='~~trust("ca.pem")'): return f'call SysSleep .7\nc = .TLSSocket~new("localhost", {port}, .TLSOptions~new{o})\n{body}\n::requires "oosockets.cls"\n'
SAY='c~lineOut("hello"); say "PEER:" c~lineIn; c~close'
PAIR='p = .TCPServerSocket~new(0)\ns = .TCPSocket~new("localhost", p~localPort)\npeer = p~accept\n'
END='\ncall SysSleep .5\nexit\n'
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.hazmat.primitives import hashes
PIN=pkcs12.load_key_and_certificates(open('server.p12','rb').read(),b'secret')[1].fingerprint(hashes.SHA256()).hex(':').upper()
X={ # name: pre, post, client program, substitutions
'SocketsTCPServer':dict(peer=tc(18888,SAY),sub=[('8888','18888')]),
'SocketsSession':dict(peer=tc(18888,SAY),sub=[('8888','18888')]),
'SocketsBinaryServer':dict(peerof='SocketsBinaryClient',sub=[('8888','18888')]),'SocketsBinaryClient':dict(first='SocketsBinaryServer',sub=[('8888','18888')]),
'SocketsMixedServer':dict(peerof='SocketsMixedClient',sub=[('8888','18888')]),'SocketsMixedClient':dict(first='SocketsMixedServer',sub=[('8888','18888')]),
'SocketsUnixServer':dict(peer='call SysSleep .7\nc = .UnixSocket~new("/tmp/hello.sock")\n'+SAY+'\n::requires "oosockets.cls"\n'),
'SocketsUnixClient':dict(first='SocketsUnixServer'),'SocketsUDPServer':dict(peerof='SocketsUDPClient'),'SocketsUDPClient':dict(first='SocketsUDPServer'),
'SocketsUnixDatagramServer':dict(peerof='SocketsUnixDatagramClient'),'SocketsUnixDatagramClient':dict(first='SocketsUnixDatagramServer'),
'SocketsMulticastReceiver':dict(peerof='SocketsMulticastSender'),'SocketsMulticastSender':{},
'SocketsTLSServer':dict(peerof='SocketsTLSClient',sub=[('9999','19999'),('server.pem','selfsigned.pem')]),
'SocketsTLSClient':dict(first='SocketsTLSServer',sub=[('9999','19999')]),
'SocketsDTLSServer':dict(peerof='SocketsDTLSClient',sub=[('server.pem','selfsigned.pem')]),'SocketsDTLSClient':dict(first='SocketsDTLSServer'),
'SocketsNetwork':dict(pre=DNS),
'SocketsWhatProxyHTTPS':dict(sub=[('443)','443, , , .TLSOptions~new~~trust("company-ca.pem"))')]),
'SocketsProxyBind':dict(oneshot=1,peer=tc(11080,'say "PEER:" c~lineIn; c~close')),
'SocketsProxyUDP':dict(pre='r = .UDPSocket~new(7, "127.0.0.1")\n.Back~new~start("run", r)\n',post='r~close\nexit\n::class Back\n::method run\n  use arg r\n  d = r~receive\n  r~send(d~data~upper, d~address, d~port)\n'),
'SocketsCatchNotready':dict(pre=CL+'s~lineOut("one line")\n'),
'SocketsTrust':dict(sub=[('9999','19996')],first='TLSServerSocket',post='s~lineOut("hello"); say s~lineIn\n'),
'TLSServerSocket':dict(sub=[('9999','19996')],session=1,peerof='SocketsTrust'),
'SocketsClientCertificatesServer':dict(sub=[('9999','19998')],peer=tl(19998,'say c~acceptedIssuers~makeString("L","; ")\ncall SysSleep .5','~~trust("ca.pem")~~certificate("ada.p12","secret")'),oneshot=1),
'SocketsStaplingServer':dict(post='c = srv~accept; c~lineOut(c~lineIn~upper); c~close\n',oneshot=1,peer=tl(8443,'say c~stapledResponse~statusOf(c~peerCertificate)~status\n'+SAY)),
'SocketsStaplingFetch':dict(post='c = srv~accept; c~lineOut(c~lineIn~upper); c~close; say "problems:" opts2()\nexit\nopts2: return srvOpts~problems~items\n',oneshot=1,peer=tl(8443,'say c~stapledResponse~statusOf(c~peerCertificate)~status\n'+SAY)),
'SocketsResumptionServer':dict(sub=[('9999','19995'),('server.pem','selfsigned.pem')],oneshot=1,peer='call SysSleep .7\no = .TLSOptions~new~~trust("server-cert.pem"); o~resumption = .true\ndo 2\n  c = .TLSSocket~new("localhost", 19995, o); '+SAY+'\nend\n::requires "oosockets.cls"\n'),
'SocketsOnline':{},'SocketsResumption':dict(sub=[('443','18445')]),
'TCPSocketAbort':dict(pre=PAIR+'request = "x"\n',post='exit\nvalid: return .false\n'),
'TCPSocketAcceptedIssuers':dict(pre='opts = .TLSOptions~new\n'),
'TCPSocketAdopt':dict(inetd=1),
'TCPSocketAvailable':dict(pre=PAIR+'peer~charOut("data"); call SysSleep .2\n',post='say data\n'),
'TCPSocketLinger':dict(pre=PAIR+'lastWords = "bye"\npeer~~start("lineIn"); peer~start("close")\n'),
'TCPSocketNew':dict(sub=[('"192.0.2.10"','"127.0.0.9"'),('"192.0.2.11"','"127.0.0.1"'),('"192.168.1.10"','"127.0.0.1"')]),
'TCPSocketOption':dict(pre=PAIR),'TCPSocketOptionsOfOne':dict(pre=PAIR),
'TCPSocketOptions':dict(pre='name = "TCP_NODELAY"\n'),
'TCPSocketPeek':dict(pre='srv = .TCPServerSocket~new(18443)\noptions = .TLSOptions~new~~certificate("server.p12","secret")\n',oneshot=1,peer=tl(18443,'c~lineOut("over TLS")\ncall SysSleep .5')),
'TCPSocketPeerCertificate':dict(pre='o = .TLSOptions~new~~certificate("server.p12","secret")~~trust("clients-ca.pem")\no~clientCertificate = "request"\nsrv = .TLSServerSocket~new(19997, o)\n',oneshot=1,peer=tl(19997,'call SysSleep .7','~~trust("ca.pem")~~certificate("ada.p12","secret")')),
'TCPSocketMakeArray':dict(sub=[('5000','15000')],pre='srv = .TCPServerSocket~new(15000)\n.Feeder~new~start("feed", srv)\n',post='exit\n::class Feeder\n::method feed\n  use arg srv\n  c = srv~accept\n  c~lineOut("one"); c~lineOut("two"); c~close\n'),
'TCPSocketSupplier':dict(pre=PAIR+'peer~lineOut("one"); peer~lineOut("two"); peer~close\n'),
'TCPSocketReadable':dict(pre=PAIR+'peer~lineOut("a line"); call SysSleep .2\n'),
'TCPSocketReceiveBufferSize':dict(pre=PAIR),'TCPSocketSendUrgent':dict(pre=PAIR,post='call SysSleep .2; say c2x(peer~readUrgent)\n'),
'TCPServerSocketAdopt':dict(post='say srv\n'),
'TCPServerSocketReceiveBufferSize':dict(sub=[('7000','17000')],post='say server~receiveBufferSize\n'),
'UnixSocketPeerProcess':dict(pre='srv = .UnixServerSocket~new("/tmp/pp.sock", .true)\nc = .UnixSocket~new("/tmp/pp.sock")\n',post='say c~lineIn; srv~close\n'),
'TLSOptionsCertificate':dict(sub=[('443','18444'),('"legacy','"legacy')],post='srv~close\n'),
'TLSOptionsPin':dict(pre='',sub=[(re.search(r'"(6B:[^"]+)"',s).group(1),PIN)],post='say s~remotePort\n'),
'SocketsMakeCertificate':dict(post='say .TLSOptions~new~~certificate("made.pem")~~trust("made-cert.pem")~string\n',sub=[('server.pem','made.pem'),('server-cert.pem','made-cert.pem')]),
'Certificate':dict(sub=[('server.pem','selfsigned.pem')]),
'CertificateSelfSigned':dict(post='say .TLSOptions~new~~certificate("www-new.pem")~string\n',sub=[('www.pem','www-new.pem')]),
'CertificateNotAfter':dict(pre='s = .TLSSocket~new("www.example.org", 443)\n'),
'OCSPResponse':dict(sub=[('server.pem','www.pem')]),
'UDPSocketDisconnect':dict(pre='r = .UDPSocket~new(5000)\n',post='say r~receive; say r~receive\n',sub=[('192.0.2.10','127.0.0.1'),('192.0.2.11','127.0.0.1')]),
'MulticastSocketReceive':dict(peerof='MulticastSocketSend'),
'DTLSServerSocket':dict(peerof='DTLSSocket',sub=[('server.pem','selfsigned.pem')]),'DTLSSocket':dict(first='DTLSServerSocket'),'DTLSSocketViaProxy':dict(first='DTLSServerSocket'),
'DatagramLocalAddress':dict(oneshot=1,peer='''call SysSleep .7
u = .UDPSocket~new; u~receiveTimeout = 3
u~send("a","127.0.0.1",5000); call SysSleep .3; u~send("b","127.0.0.2",5001); say "PEER:" u~receive
::requires "oosockets.cls"'''),
'DatagramPeerProcess':dict(pre='srv = .UnixDatagramSocket~new("/tmp/dp.s", .true)\nc = .UnixDatagramSocket~new; c~send("hi","/tmp/dp.s")\ndo 1\n',post='end\nsrv~close; say "done"\n',sub=[('"backup"','"root"')]),
'DNSRecord':dict(pre=DNS),'DNSRecordRdata':dict(pre=DNS),
'Network':dict(pre=DNS+'server = .TCPServerSocket~new(0); udp = .UDPSocket~new; udp~send("x","localhost",udp~localPort)\n',post='say ready[1]\n'),
'NetworkLookup':dict(pre=DNS),'NetworkNameServerTimeout':dict(pre=DNS),
'NetworkNameServers':dict(sub=[('"1.1.1.1", "2606:4700:4700::1111"','"127.0.0.1 5353"')]),
'SocketsLoopServer':dict(peer=tc(18888,SAY),sub=[('8888','18888')]),
'SocketLoopChat':dict(sub=[('8888','18890')],peer='call SysSleep .7\na = .TCPSocket~new("localhost", 18890); b = .TCPSocket~new("localhost", 18890)\ncall SysSleep .3; a~lineOut("hello"); say "PEER:" b~lineIn; a~close; b~close\n::requires "oosockets.cls"\n'),
'NetworkSelect':dict(sub=[('8888','18889')],peer=tc(18889,SAY)),
}
E=dict((k,(t,a,html.unescape(c))) for k,t,a,c in ex)
def build(k):
    c=E[k][2]; x=X.get(k,{})
    c='\n'.join(l for l in c.split('\n') if l.strip()!='...')
    for a,b in x.get('sub',[]): assert a in c,(k,a); c=c.replace(a,b)
    m=re.search(r'^::',c,re.M); code,d=(c[:m.start()],c[m.start():]) if m else (c,'')
    if x.get('session'): d=re.search(r'^::class Session.*',E['SocketsSession'][2],re.S|re.M).group(0)
    if 'oosockets.cls' not in d: d+='\n::requires "oosockets.cls"\n'
    f=k+'.rex'; open(f,'w').write(x.get('pre','')+code+x.get('post','')+d); return f
def run(f,t=12,**k):
    p=subprocess.run(['timeout','-s','KILL',str(t),'rexx',f],capture_output=True,text=True,**k); return p.returncode,(p.stdout+p.stderr).strip()
bad=0; only=sys.argv[1:]
for k,(t,a,c) in E.items():
    if 'rexx' not in a or (only and k not in only): continue
    x=X.get(k,{}); f=build(k)
    if x.get('inetd'):
        p=subprocess.run(['bash','-c',f'python3 - <<"P"\nimport socket,subprocess\nl=socket.create_server(("127.0.0.1",0));c=socket.create_connection(l.getsockname());s,_=l.accept()\nsubprocess.run(["rexx","{f}"],stdin=s);print(c.recv(99))\nP'],capture_output=True,text=True); rc,o=p.returncode,p.stdout+p.stderr
    elif 'first' in x:
        b=subprocess.Popen(['rexx',build(x['first'])],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); time.sleep(1.2); rc,o=run(f); b.kill(); b.wait()
    elif 'peer' in x or 'peerof' in x:
        b=subprocess.Popen(['rexx',f],stdout=open('o.txt','w'),stderr=subprocess.STDOUT); time.sleep(1)
        if 'peer' in x: open('peer.rex','w').write(x['peer']); pf='peer.rex'
        else: pf=build(x['peerof'])
        rc,o=run(pf); time.sleep(.8); alive=b.poll() is None; b.kill() if alive else 0; b.wait()
        o2=open('o.txt').read().strip(); o=f'[client] {o}\n[server{" still serving" if alive else ""}] {o2}'
        if not alive and not x.get('oneshot'): rc=rc or 99
        if not alive and b.returncode: rc=b.returncode
        if alive and x.get('oneshot'): rc=98
    else: rc,o=run(f)
    flag='ok ' if rc==0 else 'BAD'; bad+=rc!=0
    print(f'{flag} {k} rc={rc}'); print('\n'.join('      '+l for l in o.split('\n')[:14]))
print('bad:',bad)
