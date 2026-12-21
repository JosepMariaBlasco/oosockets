$ErrorActionPreference = "Continue"
$k = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
function T($what) { Write-Host "=== $what" }
T "as it comes"; .\win.exe
Set-ItemProperty $k ProxyServer "proxy.example:3128"; Set-ItemProperty $k ProxyEnable 1; Set-ItemProperty $k ProxyOverride "*.local;10.*;<local>"
T "one proxy, by the registry"; .\win.exe
Set-ItemProperty $k ProxyServer "http=a.example:1;https=b.example:2;ftp=c.example:3;socks=d.example:4"
T "one for each"; .\win.exe
Set-ItemProperty $k ProxyServer "http://user:pw@proxy.example:3128"
T "with a scheme and a password"; .\win.exe
Set-ItemProperty $k ProxyEnable 0
T "turned off"; .\win.exe
Set-ItemProperty $k AutoConfigURL "http://127.0.0.1:18080/proxy.pac"
T "a script"; .\win.exe "http://127.0.0.1:18080/proxy.pac" https://any.example/ https://direct.example/ https://two.example/ https://socks5.example/ https://https.example/ https://lookup.example/ https://url.example/a/b?c http://any.example:81/ https://any.example/ ftp://any.example/ foo://any.example/
Remove-ItemProperty $k AutoConfigURL
T "scripts that fail"
foreach ($s in "bad.pac", "none.pac", "slow.pac") { .\win.exe "http://127.0.0.1:18080/$s" https://any.example/ }
.\win.exe "http://127.0.0.1:1/x.pac" https://any.example/
Copy-Item proxy.pac C:\proxy.pac
.\win.exe "file:///C:/proxy.pac" https://any.example/
T "detect"; .\win.exe detect
netsh winhttp set proxy "m.example:8080" "*.corp;<local>"
T "the machine's (netsh winhttp)"; .\win.exe
netsh winhttp reset proxy
