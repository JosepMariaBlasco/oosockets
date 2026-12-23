// CFNetwork with settings made by hand; and FTP's put with SystemConfiguration
#include <cstdio>
#include <cstring>
#include <initializer_list>
#include <CFNetwork/CFNetwork.h>
#include <SystemConfiguration/SystemConfiguration.h>
static CFNumberRef num(int n) { return CFNumberCreate(nullptr, kCFNumberIntType, &n); }
static void add(CFMutableDictionaryRef d) {
    CFDictionarySetValue(d, CFSTR("FTPEnable"), num(1)); CFDictionarySetValue(d, CFSTR("FTPProxy"), CFSTR("f.example")); CFDictionarySetValue(d, CFSTR("FTPPort"), num(4)); }
int main(int argc, char **argv) {
    if (argc == 1) {
        CFDictionaryRef s = CFNetworkCopySystemProxySettings(); CFMutableDictionaryRef d = CFDictionaryCreateMutableCopy(nullptr, 0, s); add(d);
        for (CFStringRef u : {CFSTR("ftp://a.example/"), CFSTR("https://a.example/"), CFSTR("ftp://x.local/")}) {
            CFURLRef url = CFURLCreateWithString(nullptr, u, nullptr); CFShow(u); CFShow(CFNetworkCopyProxiesForURL(url, d)); }
        return 0;
    }
    SCPreferencesRef p = SCPreferencesCreate(nullptr, CFSTR("probe"), nullptr);
    CFStringRef id = CFStringCreateWithCString(nullptr, argv[1], kCFStringEncodingUTF8);
    SCNetworkServiceRef s = SCNetworkServiceCopy(p, id);
    SCNetworkProtocolRef x = SCNetworkServiceCopyProtocol(s, kSCNetworkProtocolTypeProxies);
    CFMutableDictionaryRef d = CFDictionaryCreateMutableCopy(nullptr, 0, SCNetworkProtocolGetConfiguration(x)); add(d);
    bool a = SCNetworkProtocolSetConfiguration(x, d), b = SCPreferencesCommitChanges(p), c = SCPreferencesApplyChanges(p);
    printf("set %d commit %d apply %d (%s)\n", a, b, c, SCErrorString(SCError()));
}
