#include <CFNetwork/CFNetwork.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <string>
static double now() { return CFAbsoluteTimeGetCurrent() * 1000; }
static void show(const char *k, CFTypeRef t) { CFStringRef s = t ? CFCopyDescription(t) : CFSTR("null"); char b[4000]; CFStringGetCString(s, b, sizeof b, kCFStringEncodingUTF8); printf("  %s %s\n", k, b); }
struct R { CFArrayRef a; CFErrorRef e; bool done; };
static void cb(void *c, CFArrayRef a, CFErrorRef e) { R *r = (R *)c; r->a = a ? (CFArrayRef)CFRetain(a) : 0; r->e = e ? (CFErrorRef)CFRetain(e) : 0; r->done = true; CFRunLoopStop(CFRunLoopGetCurrent()); }
int main(int c, char **v)
{
    CFDictionaryRef d = CFNetworkCopySystemProxySettings(); show("settings", d);
    for (int i = 1; i < c; i++)
    {
        CFURLRef u = CFURLCreateWithBytes(0, (const UInt8 *)v[i], strlen(v[i]), kCFStringEncodingUTF8, 0);
        double t = now(); CFArrayRef a = CFNetworkCopyProxiesForURL(u, d);
        printf(" %s (%.0f ms)\n", v[i], now() - t);
        for (CFIndex n = 0; n < CFArrayGetCount(a); n++)
        {
            CFDictionaryRef x = (CFDictionaryRef)CFArrayGetValueAtIndex(a, n); show("->", x);
            if (CFEqual(CFDictionaryGetValue(x, kCFProxyTypeKey), kCFProxyTypeAutoConfigurationURL))
            {
                R r = {}; CFStreamClientContext k = {0, &r, 0, 0, 0}; t = now();
                CFRunLoopSourceRef s = CFNetworkExecuteProxyAutoConfigurationURL((CFURLRef)CFDictionaryGetValue(x, kCFProxyAutoConfigurationURLKey), u, cb, &k);
                CFStringRef m = CFSTR("ooSockets"); CFRunLoopAddSource(CFRunLoopGetCurrent(), s, m);
                CFRunLoopRunInMode(m, 3, false);
                printf("  script: done=%d %.0f ms\n", r.done, now() - t); if (r.a) show("  =", r.a); if (r.e) show("  error", r.e);
                CFRunLoopSourceInvalidate(s); CFRunLoopRemoveSource(CFRunLoopGetCurrent(), s, m); CFRelease(s);
            }
        }
    }
}
