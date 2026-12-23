#include <cstdio>
#include "../../src/sysproxy.h"
static CFNumberRef num(int n) { return CFNumberCreate(nullptr, kCFNumberIntType, &n); }
int main() {
    for (const char *u : {"ftp://a.example/", "https://a.example/", "ftp://x.local/"}) { printf("%s ->", u); for (auto &s : systemProxy(u, 3000, false)) printf(" [%s]", s.c_str()); printf("\n"); }
    static const sysproxy::Net net; CFMutableDictionaryRef d = CFDictionaryCreateMutableCopy(nullptr, 0, net.settings());
    CFDictionarySetValue(d, CFSTR("FTPEnable"), num(1)); CFDictionarySetValue(d, CFSTR("FTPProxy"), CFSTR("f.example")); CFDictionarySetValue(d, CFSTR("FTPPort"), num(4));
    ProxyAnswer out(1, "LIST"); sysproxy::entries(net, net.proxies(CFURLCreateWithString(nullptr, CFSTR("ftp://a.example/"), nullptr), d), out, false);
    printf("by hand ->"); for (auto &s : out) printf(" [%s]", s.c_str()); printf("\n");
}
