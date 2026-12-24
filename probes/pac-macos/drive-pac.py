import socket,subprocess,sys,time
def run(script,test=None,env={},url="https://a.example/",host="a.example",answers={}):
    a,b=socket.socketpair(); a.settimeout(3)
    p=subprocess.Popen([sys.argv[1]]+([test] if test else []),stdin=b,stdout=b,env=env); b.close()
    s=script if isinstance(script,bytes) else script.encode()
    try: a.sendall(b"%d %d %d\n"%(len(s),len(url),len(host))+s+url.encode()+host.encode())
    except OSError: pass
    f=a.makefile("rb"); out=[]
    try:
        while True:
            l=f.readline()
            if not l: out.append("DIED %d"%p.wait()); break
            l=l.decode().rstrip("\n")
            if l[0] in "46mn": a.sendall((answers.get(l,"")+"\n").encode()); out.append(l)
            else: out.append(l); break
    except socket.timeout: out.append("TIMEOUT")
    except ConnectionResetError: out.append("DIED %d"%p.wait())
    p.kill(); p.wait(); return out[-1]
bad=0
def expr(e,want,**k):
    global bad
    r=run("function FindProxyForURL(url,host){ return String(%s); }"%e,**k)
    if r!="R "+want: bad+=1; print("BAD",e,r,"not",want)
A={"4 h.example":"10.1.2.3","6 h.example":"2001:db8::1;10.1.2.3","m ":"192.0.2.7","n ":"2001:db8::7;192.0.2.7"}
for e,w in [
 ("isPlainHostName('a')","true"),("isPlainHostName('a.b')","false"),("isPlainHostName('::1')","false"),
 ("dnsDomainIs('www.a.b','.a.b')","true"),("dnsDomainIs('b','.a.b')","false"),
 ("localHostOrDomainIs('www','www.a.b')","true"),("localHostOrDomainIs('www.a.b','www.a.b')","true"),("localHostOrDomainIs('ww','www.a.b')","false"),
 ("isResolvable('h.example')","true"),("isResolvable('x')","false"),("isResolvableEx('h.example')","true"),("isResolvableEx('x')","false"),
 ("dnsResolve('x')","null"),("dnsResolveEx('x')",""),("dnsResolveEx('h.example')","2001:db8::1;10.1.2.3"),
 ("myIpAddress()","192.0.2.7"),("myIpAddressEx()","2001:db8::7;192.0.2.7"),
 ("isInNet('h.example','10.0.0.0','255.0.0.0')","true"),("isInNet('11.1.1.1','10.0.0.0','255.0.0.0')","false"),("isInNet('200.1.1.1','200.0.0.0','255.0.0.0')","true"),
 ("isInNetEx('10.1.2.3','10.0.0.0/8')","true"),("isInNetEx('10.1.2.3','10.1.2.0/25')","true"),("isInNetEx('10.1.2.200','10.1.2.0/25')","false"),
 ("isInNetEx('2001:db8::1','2001:db8::/32')","true"),("isInNetEx('2001:db9::1','2001:db8::/32')","false"),("isInNetEx('2001:db8::1','2001:db8::/129')","false"),
 ("isInNetEx('::ffff:10.1.1.1','10.0.0.0/8')","true"),("isInNetEx('10.1.1.1','::ffff:0:0/96')","true"),("isInNetEx('x','10.0.0.0/8')","false"),("isInNetEx('10.1.1.1','10.0.0.0')","false"),
 ("isInNetEx('1::2::3','::/0')","false"),("isInNetEx('1:2:3:4:5:6:7:8','::/0')","true"),("isInNetEx('1:2:3:4:5:6:7','::/0')","false"),("isInNetEx('::1','::1/128')","true"),
 ("sortIpAddressList('10.2.3.9;2001:4898:28:3:201:2ff:feea:fc14;::1;127.0.0.1;::9')","::1;::9;2001:4898:28:3:201:2ff:feea:fc14;10.2.3.9;127.0.0.1"),
 ("sortIpAddressList(' ; ')","false"),("sortIpAddressList('a;1.1.1.1')","false"),("dnsDomainLevels('a.b.c')","2"),
 ("shExpMatch('http://a.b/x','*.b/*')","true"),("shExpMatch('abc','a?c')","true"),("shExpMatch('abc','a?')","false"),("shExpMatch('a+b','a+b')","true"),
 ("shExpMatch(new Array(5000).join('a')+'b', new Array(40).join('*a')+'c')","false"),("alert('x')","undefined"),("typeof print + typeof std + typeof os","undefinedundefinedundefined"),
]: expr(e,w,answers=A)
# clock functions, with Date replaced by a fixed one: Wed 23 Dec 2026 00:30:15 UTC (Tue 22, 18:30:15 at UTC-6)
fix="var D0=Date; Date=function(){return new D0(Date0)}; "
def at(iso,e,want,tz="UTC"):
    global bad
    s="var Date0=Date.parse('%s'); var R=Date; Date=function(){ return new R(Date0); }; function FindProxyForURL(){ return String(%s); }"%(iso,e)
    r=run(s,env={"TZ":tz})
    if r!="R "+want: bad+=1; print("BAD",iso,e,tz,r,"not",want)
W="2026-12-23T00:30:15Z"
for e,w,tz in [("weekdayRange('WED')","true","UTC"),("weekdayRange('WED')","false","CST6"),("weekdayRange('WED','GMT')","true","CST6"),("weekdayRange('TUE','TUE')","true","CST6"),
 ("weekdayRange('FRI','WED')","true","UTC"),("weekdayRange('THU','TUE')","false","UTC"),("weekdayRange('X')","false","UTC"),("weekdayRange()","false","UTC"),
 ("dateRange(23)","true","UTC"),("dateRange(23)","false","CST6"),("dateRange(23,'GMT')","true","CST6"),("dateRange('DEC')","true","UTC"),("dateRange(2026)","true","UTC"),("dateRange(2025)","false","UTC"),
 ("dateRange(20,25)","true","UTC"),("dateRange(24,22)","false","UTC"),("dateRange(24,23)","true","UTC"),("dateRange('NOV','FEB')","true","UTC"),("dateRange('JAN','NOV')","false","UTC"),
 ("dateRange(24,'DEC',5,'JAN')","false","UTC"),("dateRange(20,'DEC',5,'JAN')","true","UTC"),("dateRange('DEC',2026,'JAN',2027)","true","UTC"),("dateRange(24,'DEC',2026,1,'JAN',2027)","false","UTC"),("dateRange(23,'DEC',2026,1,'JAN',2027)","true","UTC"),
 ("dateRange(1,'JAN',2)","false","UTC"),("dateRange()","false","UTC"),
 ("timeRange(0)","true","UTC"),("timeRange(18)","true","CST6"),("timeRange(0,'GMT')","true","CST6"),("timeRange(9,17)","false","UTC"),("timeRange(0,0)","true","UTC"),
 ("timeRange(0,30,0,30)","true","UTC"),("timeRange(0,31,0,40)","false","UTC"),("timeRange(23,0,1,0)","true","UTC"),("timeRange(0,30,16,0,30,20)","false","UTC"),("timeRange(0,30,15,0,30,15)","true","UTC")]: at(W,e,w,tz)
f="function FindProxyForURL(u,h){return %s}"
for name,s,k in [("latin1",b"// caf\xe9\n"+(f%'"PROXY \\u0061:1"').encode(),{}),("bom",b"\xef\xbb\xbf"+(f%'"DIRECT"').encode(),{}),("let","const FindProxyForURL = (u,h) => `PROXY ${h}:1 ${u}`;",{}),
 ("null",f%"null",{}),("none","var x",{}),("throws",f%"timeRange(1,2,3)",{}),("newline",f%'"a\\nR b"',{}),("syntax","function (",{}),("strict leak","x=1;"+f%'""+x',{}),
 ("loop",f%"eval('while(1);')",{}),("memory","var a=[];while(1)a.push(new Array(1e4).join('x')+a.length)",{}),
 ("file",f%'"DIRECT"',{"test":"file"}),("i386",f%'"DIRECT"',{"test":"i386"}),("inherited",f%'"DIRECT"',{"test":"inherited"}),("override","function isPlainHostName(){return 7};"+f%"''+isPlainHostName()",{}),("long",f%'new Array(1e6).join("x")',{})]:
    print(name,"->",run(s,**k)[:70])
print("bad",bad)
