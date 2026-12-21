
$p = "http://127.0.0.1:18080"
.\win.exe ex 20000 "$p/proxy.pac" https://any.example/ https://direct.example/ https://two.example/ https://socks5.example/ https://https.example/ https://lookup.example/ https://url.example/a/b?c http://any.example:81/ foo://any.example/ https://localhost/ https://10.1.2.3/ https://[2001:db8::1]:8443/ https://xn--mller-kva.at/
foreach ($s in "bad.pac", "none.pac", "slow.pac") { .\win.exe ex 20000 "$p/$s" https://any.example/ }
.\win.exe ex 20000 "http://127.0.0.1:1/x.pac" https://any.example/
.\win.exe ex 20000 "http://192.0.2.1/x.pac" https://any.example/
"=== not waited for"
.\win.exe ex 300 "$p/slow.pac?2" https://any.example/
.\win.exe ex 300 "http://192.0.2.2/x.pac" https://any.example/
