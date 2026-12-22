function FindProxyForURL(url, host) {
  if (isPlainHostName(host) || dnsDomainIs(host, ".corp.example") || shExpMatch(host, "*.local")) return "DIRECT";
  if (isInNet(dnsResolve(host), "10.0.0.0", "255.0.0.0")) return "PROXY in:3128";
  if (url.substring(0, 6) == "https:") return "SOCKS b:2; PROXY a:1; DIRECT";
  return "PROXY a:1";
}
