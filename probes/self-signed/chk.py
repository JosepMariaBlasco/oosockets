import glob,subprocess,sys
fs=sorted(glob.glob(sys.argv[1]+'/c*.pem')); open(sys.argv[1]+'/all.txt','w').write(''.join(open(f).read().split('-----BEGIN PRIVATE')[0] for f in fs))
ok=0
for i in range(0,len(fs),250):
    r=subprocess.run(['openssl','verify','-x509_strict','-check_ss_sig','-purpose','sslserver','-CAfile',sys.argv[1]+'/all.txt']+fs[i:i+250],capture_output=True,text=True)
    ok+=r.stdout.count(': OK'); 
    if r.returncode: print(r.stdout[-300:],r.stderr[-300:])
print(ok,'of',len(fs),'verified')
