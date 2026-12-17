# Windows' weak host model on every interface, IPv4 and IPv6 (run as an
# administrator; the CI's machines only: it stays until it is set back).
foreach ($f in 'ipv4', 'ipv6') {
  foreach ($i in (Get-NetIPInterface -AddressFamily $f)) {
    netsh interface $f set interface $($i.ifIndex) weakhostsend=enabled weakhostreceive=enabled | Out-Null
  }
}
Get-NetIPInterface | Format-Table -AutoSize ifIndex, InterfaceAlias, AddressFamily, WeakHostSend, WeakHostReceive
Get-NetIPAddress | Format-Table -AutoSize ifIndex, IPAddress, PrefixLength, AddressState
