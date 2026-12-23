/* ftpask.c: what macOS tells programs of the FTP proxy: the FTP keys of
   SCDynamicStoreCopyProxies and of CFNetworkCopySystemProxySettings, and the
   proxies CFNetworkCopyProxiesForURL gives for ftp:// and https://, first with
   the system's settings, then with them plus an FTP proxy put in by hand.
   Rony's check of ooSockets' FTP proxy (23/12/2026). */
#include <CoreFoundation/CoreFoundation.h>
#include <SystemConfiguration/SystemConfiguration.h>
#include <CFNetwork/CFNetwork.h>
#include <stdio.h>

static void show(const char *label, CFTypeRef v)
{
    char buf[512] = "(none)";
    if (v != NULL)
    {
        CFStringRef d = CFCopyDescription(v);
        CFStringGetCString(d, buf, sizeof buf, kCFStringEncodingUTF8);
        CFRelease(d);
    }
    printf("  %-28s %s\n", label, buf);
}

static void keys(const char *where, CFDictionaryRef d)
{
    printf("%s:\n", where);
    show("FTPEnable", d ? CFDictionaryGetValue(d, CFSTR("FTPEnable")) : NULL);
    show("FTPProxy", d ? CFDictionaryGetValue(d, CFSTR("FTPProxy")) : NULL);
    show("FTPPort", d ? CFDictionaryGetValue(d, CFSTR("FTPPort")) : NULL);
    show("HTTPSEnable", d ? CFDictionaryGetValue(d, CFSTR("HTTPSEnable")) : NULL);
    show("HTTPSProxy", d ? CFDictionaryGetValue(d, CFSTR("HTTPSProxy")) : NULL);
}

static void proxies(const char *label, const char *url, CFDictionaryRef settings)
{
    CFStringRef s = CFStringCreateWithCString(NULL, url, kCFStringEncodingUTF8);
    CFURLRef u = CFURLCreateWithString(NULL, s, NULL);
    CFArrayRef l = CFNetworkCopyProxiesForURL(u, settings);
    printf("%s %s:\n", label, url);
    for (CFIndex i = 0; l && i < CFArrayGetCount(l); i++)
    {
        CFDictionaryRef p = CFArrayGetValueAtIndex(l, i);
        char t[64] = "?", h[128] = "", line[300];
        CFStringRef type = CFDictionaryGetValue(p, kCFProxyTypeKey);
        CFStringRef host = CFDictionaryGetValue(p, kCFProxyHostNameKey);
        CFNumberRef port = CFDictionaryGetValue(p, kCFProxyPortNumberKey);
        int n = 0;
        if (type) CFStringGetCString(type, t, sizeof t, kCFStringEncodingUTF8);
        if (host) CFStringGetCString(host, h, sizeof h, kCFStringEncodingUTF8);
        if (port) CFNumberGetValue(port, kCFNumberIntType, &n);
        snprintf(line, sizeof line, "  %ld: %s %s %d", (long)i + 1, t, h, n);
        puts(line);
    }
    if (l) CFRelease(l);
    CFRelease(u); CFRelease(s);
}

int main(void)
{
    CFDictionaryRef store = SCDynamicStoreCopyProxies(NULL);
    CFDictionaryRef sys = CFNetworkCopySystemProxySettings();
    keys("SCDynamicStoreCopyProxies", store);
    keys("CFNetworkCopySystemProxySettings", sys);
    proxies("system settings,", "ftp://ftp.example.net/", sys);
    proxies("system settings,", "https://www.rexxla.org/", sys);
    CFMutableDictionaryRef mine = CFDictionaryCreateMutableCopy(NULL, 0, sys);
    int port = 2121, one = 1;
    CFNumberRef nport = CFNumberCreate(NULL, kCFNumberIntType, &port);
    CFNumberRef non = CFNumberCreate(NULL, kCFNumberIntType, &one);
    CFDictionarySetValue(mine, CFSTR("FTPEnable"), non);
    CFDictionarySetValue(mine, CFSTR("FTPProxy"), CFSTR("byhand.example"));
    CFDictionarySetValue(mine, CFSTR("FTPPort"), nport);
    proxies("settings + FTP by hand,", "ftp://ftp.example.net/", mine);
    return 0;
}
