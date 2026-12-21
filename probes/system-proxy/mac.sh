#!/bin/bash
n="$(networksetup -listallnetworkservices | sed -n 2p)"; networksetup -listallnetworkservices; route -n get default | grep interface; networksetup -listnetworkserviceorder
for i in "Ethernet" "Wi-Fi"; do networksetup -getinfo "$i" 2>/dev/null | grep -q "IP address: [0-9]" && n="$i"; done; echo "service: $n"
s() { sudo networksetup "$@"; sleep 1; }
U="https://any.example/ http://any.example/ https://x.local/ https://10.1.2.3/ https://plain/ https://localhost/ https://127.0.0.1/ ftp://any.example/ foo://any.example/ wss://any.example/"
echo "=== as it comes"; ./mac https://any.example/
s -setsecurewebproxy "$n" b.example 2; s -setwebproxy "$n" a.example 1; s -setproxybypassdomains "$n" "*.local" "10.0.0.0/8" plain
echo "=== web and secure web"; ./mac $U
s -setwebproxystate "$n" off; s -setsecurewebproxystate "$n" off; s -setsocksfirewallproxy "$n" d.example 4
echo "=== socks"; ./mac https://any.example/ http://any.example/ foo://any.example/
s -setsocksfirewallproxystate "$n" off; s -setsecurewebproxy "$n" b.example 2 on ana secret
echo "=== with a password"; ./mac https://any.example/
s -setsecurewebproxystate "$n" off
P="https://any.example/ https://direct.example/ https://two.example/ https://socks5.example/ https://https.example/ https://lookup.example/ https://url.example/a/b?c foo://any.example/ https://x.local/ https://localhost/"
s -setautoproxyurl "$n" http://127.0.0.1:18080/proxy.pac
echo "=== script"; ./mac $P
for f in bad none slow; do s -setautoproxyurl "$n" http://127.0.0.1:18080/$f.pac; echo "=== $f"; ./mac https://any.example/; done
s -setautoproxyurl "$n" "file://$PWD/proxy.pac"; echo "=== file"; ./mac https://any.example/
s -setautoproxystate "$n" off; s -setproxyautodiscovery "$n" on; echo "=== discovery"; ./mac https://any.example/
s -setproxyautodiscovery "$n" off
