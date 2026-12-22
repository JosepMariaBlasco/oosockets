function FindProxyForURL(url, host) {
  if (host == "two.example") return "SOCKS b.example:2; PROXY a.example:1; DIRECT";
  if (host == "five.example") return "SOCKS5 f.example:5; SOCKS4 g.example:4";
  if (host == "tls.example") return "HTTPS c.example:3; PROXY d.example:4";
  return "PROXY pac.example:3128";
}
