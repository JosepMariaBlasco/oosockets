/*
 * Rony's point of 11/12/2026: can macOS's own revocation check be switched
 * off without losing its fetching of missing intermediates?
 *
 * st chain.pem host: evaluates the certificates in chain.pem (the server's
 * own first, as the server sent them) for host with SecTrust, as ooSockets
 * does (SecPolicyCreateSSL(true, host), SecTrustEvaluateWithError), in these
 * modes:
 *   asis      as ooSockets does today
 *   norevnet  + SecPolicyCreateRevocation(kSecRevocationNetworkAccessDisabled)
 *   nofetch   SecTrustSetNetworkFetchAllowed(false)
 *   ask       + SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod)
 *   leafonly  the server's own certificate alone, as asis (do intermediates
 *             get fetched?), then leafonly-norevnet and leafonly-nofetch
 * Prints one line per mode: accepted, or the error's code and text.
 */
#include <Security/Security.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static CFMutableArrayRef readChain(const char *file)
{
    FILE *f = fopen(file, "rb");
    if (!f) { perror(file); exit(2); }
    fseek(f, 0, SEEK_END); long n = ftell(f); rewind(f);
    char *b = malloc(n + 1); fread(b, 1, n, f); b[n] = 0; fclose(f);
    CFMutableArrayRef certs = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    const char *p = b;
    for (;;) {
        const char *s = strstr(p, "-----BEGIN CERTIFICATE-----");
        if (!s) break;
        const char *e = strstr(s, "-----END CERTIFICATE-----");
        if (!e) break;
        e += strlen("-----END CERTIFICATE-----");
        CFDataRef pem = CFDataCreate(NULL, (const UInt8 *)s, e - s);
        CFArrayRef items = NULL;
        SecExternalFormat fmt = kSecFormatPEMSequence;
        SecExternalItemType type = kSecItemTypeCertificate;
        if (SecItemImport(pem, NULL, &fmt, &type, 0, NULL, NULL, &items) == errSecSuccess && items) {
            for (CFIndex i = 0; i < CFArrayGetCount(items); i++)
                CFArrayAppendValue(certs, CFArrayGetValueAtIndex(items, i));
            CFRelease(items);
        }
        CFRelease(pem);
        p = e;
    }
    free(b);
    return certs;
}

static void evaluate(const char *mode, CFArrayRef certs, const char *host)
{
    CFStringRef h = CFStringCreateWithCString(NULL, host, kCFStringEncodingUTF8);
    CFMutableArrayRef policies = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    SecPolicyRef ssl = SecPolicyCreateSSL(true, h);
    CFArrayAppendValue(policies, ssl);
    if (strstr(mode, "norevnet")) {
        SecPolicyRef r = SecPolicyCreateRevocation(kSecRevocationNetworkAccessDisabled);
        CFArrayAppendValue(policies, r);
    }
    if (strcmp(mode, "ask") == 0) {
        SecPolicyRef r = SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod);
        CFArrayAppendValue(policies, r);
    }
    SecTrustRef trust = NULL;
    OSStatus st = SecTrustCreateWithCertificates(certs, policies, &trust);
    if (st != errSecSuccess) { printf("  %-18s create failed %d\n", mode, (int)st); return; }
    if (strstr(mode, "nofetch")) SecTrustSetNetworkFetchAllowed(trust, false);
    CFErrorRef err = NULL;
    bool ok = SecTrustEvaluateWithError(trust, &err);
    CFIndex n = SecTrustGetCertificateCount(trust);
    if (ok) {
        printf("  %-18s accepted (chain of %ld)\n", mode, (long)n);
    } else {
        char text[512] = "";
        CFStringRef d = err ? CFErrorCopyDescription(err) : NULL;
        if (d) { CFStringGetCString(d, text, sizeof text, kCFStringEncodingUTF8); CFRelease(d); }
        printf("  %-18s refused %ld (chain of %ld): %s\n", mode, err ? (long)CFErrorGetCode(err) : 0L,
               (long)n, text);
    }
    /* what the result dictionary says about revocation */
    CFDictionaryRef res = SecTrustCopyResult(trust);
    if (res) {
        CFTypeRef rc = CFDictionaryGetValue(res, kSecTrustRevocationChecked);
        if (rc) printf("  %-18s   kSecTrustRevocationChecked = %s\n", "",
                       CFBooleanGetValue(rc) ? "true" : "false");
        CFRelease(res);
    }
    if (err) CFRelease(err);
    CFRelease(trust);
    CFRelease(policies);
    CFRelease(h);
}

int main(int argc, char **argv)
{
    if (argc < 3) { fprintf(stderr, "st chain.pem host\n"); return 2; }
    CFMutableArrayRef chain = readChain(argv[1]);
    printf("%s: %ld certificates sent\n", argv[2], (long)CFArrayGetCount(chain));
    if (CFArrayGetCount(chain) == 0) return 1;
    evaluate("asis", chain, argv[2]);
    evaluate("norevnet", chain, argv[2]);
    evaluate("nofetch", chain, argv[2]);
    evaluate("ask", chain, argv[2]);
    CFMutableArrayRef leaf = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFArrayAppendValue(leaf, CFArrayGetValueAtIndex(chain, 0));
    evaluate("leafonly", leaf, argv[2]);
    evaluate("leafonly-norevnet", leaf, argv[2]);
    evaluate("leafonly-nofetch", leaf, argv[2]);
    return 0;
}
