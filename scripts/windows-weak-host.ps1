# Windows' weak host model on every interface, IPv4 and IPv6 (run as an
# administrator; the CI's machines only: it stays until it is set back).
# The tests want two addresses besides the loopback ones: a machine that has
# one only (GitHub's since 18/12/2026; before, Hyper-V's switch had another)
# gets a second one, on the loopback interface.
$own = @(Get-NetIPAddress -AddressFamily IPv4 |
  Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' -and $_.AddressState -eq 'Preferred' })
if ($own.Count -lt 2) {
  $lo = (Get-NetIPAddress -IPAddress 127.0.0.1).InterfaceIndex
  New-NetIPAddress -InterfaceIndex $lo -IPAddress 10.99.99.1 -PrefixLength 32 | Out-Null
  for ($n = 0; $n -lt 20; $n++) {
    if ((Get-NetIPAddress -IPAddress 10.99.99.1).AddressState -eq 'Preferred') { break }
    Start-Sleep -Milliseconds 500
  }
}
foreach ($f in 'ipv4', 'ipv6') {
  foreach ($i in (Get-NetIPInterface -AddressFamily $f)) {
    netsh interface $f set interface $($i.ifIndex) weakhostsend=enabled weakhostreceive=enabled | Out-Null
  }
}
Get-NetIPInterface | Format-Table -AutoSize ifIndex, InterfaceAlias, AddressFamily, WeakHostSend, WeakHostReceive
Get-NetIPAddress | Format-Table -AutoSize ifIndex, IPAddress, PrefixLength, AddressState
