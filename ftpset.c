/* ftpset.c: stores an FTP proxy (ftpproxy.example:2121) in the proxy settings of
   every network service, as System Settings would (SCPreferences), and applies
   them. Run as root. Rony's check of ooSockets' FTP proxy (23/12/2026). */
#include <CoreFoundation/CoreFoundation.h>
#include <SystemConfiguration/SystemConfiguration.h>
#include <stdio.h>
#include <stdbool.h>

int main(void)
{
    SCPreferencesRef p = SCPreferencesCreate(NULL, CFSTR("rony-ftp"), NULL);
    if (p == NULL || !SCPreferencesLock(p, true)) { printf("no lock: %s\n", SCErrorString(SCError())); return 1; }
    SCNetworkSetRef set = SCNetworkSetCopyCurrent(p);
    CFArrayRef services = set ? SCNetworkSetCopyServices(set) : NULL;
    int port = 2121, one = 1, done = 0;
    CFNumberRef nport = CFNumberCreate(NULL, kCFNumberIntType, &port);
    CFNumberRef non = CFNumberCreate(NULL, kCFNumberIntType, &one);
    for (CFIndex i = 0; services && i < CFArrayGetCount(services); i++)
    {
        SCNetworkServiceRef svc = (SCNetworkServiceRef)CFArrayGetValueAtIndex(services, i);
        SCNetworkProtocolRef proto = SCNetworkServiceCopyProtocol(svc, kSCNetworkProtocolTypeProxies);
        if (proto == NULL) continue;
        CFDictionaryRef old = SCNetworkProtocolGetConfiguration(proto);
        CFMutableDictionaryRef cfg = old ? CFDictionaryCreateMutableCopy(NULL, 0, old)
            : CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        CFDictionarySetValue(cfg, kSCPropNetProxiesFTPEnable, non);
        CFDictionarySetValue(cfg, kSCPropNetProxiesFTPProxy, CFSTR("ftpproxy.example"));
        CFDictionarySetValue(cfg, kSCPropNetProxiesFTPPort, nport);
        if (SCNetworkProtocolSetConfiguration(proto, cfg)) done++;
        CFRelease(cfg); CFRelease(proto);
    }
    bool ok = SCPreferencesCommitChanges(p) && SCPreferencesApplyChanges(p);
    printf("FTP proxy stored in %d services, committed and applied: %s\n", done, ok ? "yes" : SCErrorString(SCError()));
    SCPreferencesUnlock(p);
    return ok ? 0 : 1;
}
