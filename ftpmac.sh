#!/bin/sh
# ftpmac.sh: does this macOS tell programs of an FTP proxy? Set by networksetup,
# then by SCPreferences (as System Settings stores it). Rony's check (23/12/2026).
sw_vers
clang -O1 -o ftpset ftpset.c -framework CoreFoundation -framework SystemConfiguration || exit 1
clang -O1 -o ftpask ftpask.c -framework CoreFoundation -framework SystemConfiguration -framework CFNetwork || exit 1
echo "== networksetup knows FTP?"
networksetup -help 2>&1 | grep -i ftp || echo "  (no ftp option in networksetup -help)"
svc=$(networksetup -listallnetworkservices | sed -n 2p)
echo "== service: $svc; an HTTPS proxy, then an FTP proxy by networksetup"
sudo networksetup -setsecurewebproxy "$svc" secproxy.example 3129; echo "  setsecurewebproxy: exit $?"
sudo networksetup -setftpproxy "$svc" ftpproxy.example 2121 > ns.txt 2>&1; echo "  setftpproxy: exit $?, $(wc -l < ns.txt) lines of output: $(head -1 ns.txt)"
networksetup -getftpproxy "$svc" > ns.txt 2>&1; echo "  getftpproxy: exit $?: $(head -1 ns.txt)"
sleep 2
echo "== scutil --proxy"; scutil --proxy | grep -iE 'ftp|https' | sed 's/^/  /'
./ftpask
echo "== an FTP proxy stored by SCPreferences in every service"
sudo ./ftpset
sleep 3
networksetup -getftpproxy "$svc" > ns.txt 2>&1; echo "  getftpproxy: exit $?: $(head -1 ns.txt)"
echo "== scutil --proxy"; scutil --proxy | grep -iE 'ftp|https' | sed 's/^/  /'
./ftpask
