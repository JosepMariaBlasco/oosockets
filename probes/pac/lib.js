function isPlainHostName(host) { return host.indexOf(".") < 0 && host.indexOf(":") < 0; }
function dnsDomainIs(host, domain) { return host.length >= domain.length && host.substring(host.length - domain.length) === domain; }
function localHostOrDomainIs(host, full) { return host === full || (host.indexOf(".") < 0 && full.indexOf(host + ".") === 0); }
function dnsDomainLevels(host) { return host.split(".").length - 1; }
function isResolvable(host) { return dnsResolve(host) !== null; }
function pacNumber(ip) {
  var m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(ip), n = 0, i;
  if (m === null) return null;
  for (i = 1; i <= 4; i++) { if (+m[i] > 255) return null; n = n * 256 + (+m[i]); }
  return n | 0;
}
function isInNet(host, pattern, mask) {
  var a = pacNumber(host), p = pacNumber(pattern), m = pacNumber(mask);
  if (a === null) { host = dnsResolve(host); if (host === null) return false; a = pacNumber(host); }
  return a !== null && p !== null && m !== null && (a & m) === (p & m);
}
function shExpMatch(s, glob) {
  /* no regular expression: linear memory, no backtracking blow-up */
  var i = 0, j = 0, star = -1, mark = 0;
  s = String(s); glob = String(glob);
  while (i < s.length) {
    if (j < glob.length && glob.charAt(j) === "*") { star = j++; mark = i; }
    else if (j < glob.length && (glob.charAt(j) === "?" || glob.charAt(j) === s.charAt(i))) { i++; j++; }
    else if (star >= 0) { j = star + 1; i = ++mark; }
    else return false;
  }
  while (j < glob.length && glob.charAt(j) === "*") j++;
  return j === glob.length;
}
function pacDay(d) { return ["SUN","MON","TUE","WED","THU","FRI","SAT"].indexOf(d); }
function weekdayRange(a, b, z) {
  var gmt = arguments[arguments.length - 1] === "GMT", now = new Date(), d = gmt ? now.getUTCDay() : now.getDay();
  var x = pacDay(a), y = b === undefined || b === "GMT" ? x : pacDay(b);
  if (x < 0 || y < 0) return false;
  return x <= y ? x <= d && d <= y : d >= x || d <= y;
}
