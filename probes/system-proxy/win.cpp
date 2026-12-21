#include <windows.h>
#include <winhttp.h>
#include <stdio.h>
static void p(const char *k, LPWSTR s) { if (s) printf("  %s=[%ls]\n", k, s); else printf("  %s=(null)\n", k); }
static void pac(LPCWSTR script, LPCWSTR url, DWORD flags, DWORD detect, bool impersonate)
{
    LARGE_INTEGER f, a, b; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&a);
    HINTERNET h = WinHttpOpen(L"ooSockets", WINHTTP_ACCESS_TYPE_NO_PROXY, 0, 0, 0);
    WinHttpSetTimeouts(h, 2000, 2000, 2000, 2000);
    WINHTTP_AUTOPROXY_OPTIONS o = {}; o.dwFlags = flags; o.dwAutoDetectFlags = detect; o.lpszAutoConfigUrl = script; o.fAutoLogonIfChallenged = impersonate;
    WINHTTP_PROXY_INFO i = {};
    BOOL ok = WinHttpGetProxyForUrl(h, url, &o, &i); DWORD e = ok ? 0 : GetLastError();
    QueryPerformanceCounter(&b);
    printf(" %ls %ls -> ok=%d error=%lu type=%lu %.0f ms\n", script ? script : L"(detect)", url, ok, e, i.dwAccessType, 1000.0 * (b.QuadPart - a.QuadPart) / f.QuadPart);
    p("proxy", i.lpszProxy); p("bypass", i.lpszProxyBypass);
    WinHttpCloseHandle(h);
}
int wmain(int c, wchar_t **v)
{
    WINHTTP_CURRENT_USER_IE_PROXY_CONFIG g = {};
    BOOL ok = WinHttpGetIEProxyConfigForCurrentUser(&g);
    printf("user's: ok=%d error=%lu detect=%d\n", ok, ok ? 0 : GetLastError(), g.fAutoDetect);
    p("script", g.lpszAutoConfigUrl); p("proxy", g.lpszProxy); p("bypass", g.lpszProxyBypass);
    WINHTTP_PROXY_INFO i = {};
    ok = WinHttpGetDefaultProxyConfiguration(&i);
    printf("machine's: ok=%d type=%lu\n", ok, i.dwAccessType); p("proxy", i.lpszProxy); p("bypass", i.lpszProxyBypass);
    if (c > 1 && !wcscmp(v[1], L"detect")) pac(0, L"https://any.example/", WINHTTP_AUTOPROXY_AUTO_DETECT, WINHTTP_AUTO_DETECT_TYPE_DHCP | WINHTTP_AUTO_DETECT_TYPE_DNS_A, false);
    else for (int n = 2; n < c; n++) pac(v[1], v[n], WINHTTP_AUTOPROXY_CONFIG_URL, 0, false);
    return 0;
}
