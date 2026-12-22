const proxies = new Map([["www", "PROXY m:1"]]);
const FindProxyForURL = undefined === 1 ? 0 : (url, host) => {
  let [first, ...rest] = host.split(".");
  return proxies.get(first) ?? `PROXY ${rest.join("-")}:1`;
};
