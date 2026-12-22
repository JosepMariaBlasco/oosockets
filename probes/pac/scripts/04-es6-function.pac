const bypass = ["intranet", "wiki"];
function FindProxyForURL(url, host) {
  let h = host.toLowerCase();
  if (bypass.some(b => h.startsWith(b))) return "DIRECT";
  for (const s of [".example.com"]) if (h.endsWith(s)) return "PROXY e:1";
  return "DIRECT";
}
