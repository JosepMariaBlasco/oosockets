cd "$(dirname "$0")"; c++ -std=c++11 -o a a.cpp -framework CoreFoundation || exit 1
S=$(networksetup -listnetworkserviceorder | grep -B1 "Device: $(route -n get default | awk '/interface:/{print $2}'))" | head -1 | sed 's/^([0-9]*) //'); echo "service $S"
networksetup -help 2>&1 | grep -i ftp
sudo networksetup -setsecurewebproxy "$S" b.example 2; sudo networksetup -setproxybypassdomains "$S" '*.local'; sleep 1; ./a
ID=$(printf 'show State:/Network/Global/IPv4\n' | scutil | awk '/PrimaryService/{print $3}'); echo "id $ID"
try() { echo "== $1"; printf 'get %s\nd.add FTPEnable # 1\nd.add FTPProxy f.example\nd.add FTPPort # 4\nset %s\nquit\n' "$1" "$1" | sudo scutil; sleep 2; scutil --proxy; ./a; }
try State:/Network/Global/Proxies
try "Setup:/Network/Service/$ID/Proxies"
echo "== preferences"; P=/Library/Preferences/SystemConfiguration/preferences.plist
for c in "Add :NetworkServices:$ID:Proxies:FTPEnable integer 1" "Add :NetworkServices:$ID:Proxies:FTPProxy string f.example" "Add :NetworkServices:$ID:Proxies:FTPPort integer 4"; do sudo /usr/libexec/PlistBuddy -c "$c" $P; done
sudo networksetup -setwebproxy "$S" a.example 1; sleep 2; scutil --proxy; ./a
