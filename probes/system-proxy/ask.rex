/* ask.rex TARGET TIMEOUT|- DISCOVERY: what Network~proxyFor says ("none", .nil) */
parse arg target timeout discovery
if timeout == "-" then timeout = .nil
net = .Network
net~proxyDiscovery = discovery
p = net~proxyFor(target, timeout)
if p == .nil then say "none"
else say p
::requires "oosockets.cls"
