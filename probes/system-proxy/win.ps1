
$k = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
"=== only AutoConfigURL"
Get-Item $k
Set-ItemProperty $k AutoConfigURL "http://127.0.0.1:18080/proxy.pac"
.\dbg.exe https://any.example/
.\dbg.exe https://any.example/ detect
"=== and ProxyEnable 0"
Set-ItemProperty $k ProxyEnable 0
.\dbg.exe https://any.example/
"=== by Python, after proxies"
python -c "import winreg;K=winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER,r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',0,winreg.KEY_ALL_ACCESS);winreg.DeleteValue(K,'ProxyEnable');winreg.DeleteValue(K,'AutoConfigURL');winreg.SetValueEx(K,'AutoConfigURL',0,winreg.REG_SZ,'http://127.0.0.1:18080/proxy.pac')"
.\dbg.exe https://any.example/
Get-Item $k
