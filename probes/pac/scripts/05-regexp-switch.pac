var re = new RegExp("^(www|ftp)\\.example\\.(com|org)$", "i");
function FindProxyForURL(url, host) {
  switch (url.split(":")[0]) { case "http": case "https": if (re.test(host) && /ex+a/.test(host)) return "PROXY r:1"; }
  return "DIRECT";
}
