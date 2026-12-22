/* ask.rex TARGET TIMEOUT|- DISCOVERY [all]: what Network~proxyFor says ("none",
   .nil); with "all", what proxiesFor says, the items between blanks */
parse arg target timeout discovery all
if timeout == "-" then timeout = .nil
net = .Network
net~proxyDiscovery = discovery
if all == "all" then do
  out = ""
  do p over net~proxiesFor(target, timeout)
    if p == .nil then out ||= " none"
    else out ||= " " || p
  end
  say out~strip
  exit
end
p = net~proxyFor(target, timeout)
if p == .nil then say "none"
else say p
::requires "oosockets.cls"
