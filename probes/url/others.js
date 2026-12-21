// The same with Node's URL (WHATWG's).
const fs = require('fs'), D = {'http:': 80, 'https:': 443, 'ws:': 80};
for (const s of fs.readFileSync(process.argv[2], 'utf8').split('\n').slice(0, -1)) {
  try { const u = new URL(s); console.log(u.hostname.replace(/^\[|\]$/g, '') + '\t' + (u.port || D[u.protocol])); } catch (e) { console.log('-'); }
}
