cd "$(dirname "$0")"; c++ -std=c++11 -o a a.cpp -framework CoreFoundation || exit 1
S=$(networksetup -listnetworkserviceorder | grep -B1 "Device: $(route -n get default | awk '/interface:/{print $2}'))" | head -1 | sed 's/^([0-9]*) //'); echo "service $S"
networksetup -help 2>&1 | grep -i ftp
sudo networksetup -setsecurewebproxy "$S" b.example 2; sudo networksetup -setproxybypassdomains "$S" '*.local'; sleep 1; ./a
ID=$(printf 'show State:/Network/Global/IPv4\n' | scutil | awk '/PrimaryService/{print $3}'); echo "id $ID"
c++ -std=c++11 -w -o b b.cpp -framework CoreFoundation -framework CFNetwork -framework SystemConfiguration || exit 1
echo "== by hand"; ./b
echo "== SystemConfiguration"; sudo ./b "$ID"; sleep 3; scutil --proxy; ./a
printf "show Setup:/Network/Service/$ID/Proxies\nshow State:/Network/Global/Proxies\n" | scutil
