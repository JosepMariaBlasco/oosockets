domains = { ".a.example": 1, ".example.com": 1 };
function FindProxyForURL(url, host) {
  for (i in domains) { if (dnsDomainIs(host, i)) { result = "PROXY g:1"; return result; } }
  return "DIRECT";
}
