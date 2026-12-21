#define _WIN32_WINNT 0x0A00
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
struct W { HANDLE e; DWORD error, status; };
static void CALLBACK cb(HINTERNET, DWORD_PTR c, DWORD st, LPVOID info, DWORD)
{
    W *w = (W *)c; if (!w) return;
    if (st == WINHTTP_CALLBACK_STATUS_GETPROXYFORURL_COMPLETE) { w->status = st; SetEvent(w->e); }
    else if (st == WINHTTP_CALLBACK_STATUS_REQUEST_ERROR) { w->status = st; w->error = ((WINHTTP_ASYNC_RESULT *)info)->dwError; SetEvent(w->e); }
}
static void ex(LPCWSTR script, LPCWSTR url, DWORD wait)
{
    ULONGLONG a = GetTickCount64();
    HINTERNET h = WinHttpOpen(L"ooSockets", WINHTTP_ACCESS_TYPE_NO_PROXY, 0, 0, WINHTTP_FLAG_ASYNC), r = 0;
    WinHttpSetStatusCallback(h, cb, WINHTTP_CALLBACK_FLAG_REQUEST_ERROR | WINHTTP_CALLBACK_FLAG_GETPROXYFORURL_COMPLETE, 0);
    DWORD e = WinHttpCreateProxyResolver(h, &r);
    WINHTTP_AUTOPROXY_OPTIONS o = {}; o.dwFlags = WINHTTP_AUTOPROXY_CONFIG_URL; o.lpszAutoConfigUrl = script;
    W w = { CreateEvent(0, 0, 0, 0), 0, 0 };
    if (!e) e = WinHttpGetProxyForUrlEx(r, url, &o, (DWORD_PTR)&w);
    printf(" Ex %ls %ls -> %lu", script, url, e);
    if (e == ERROR_IO_PENDING) {
        DWORD x = WaitForSingleObject(w.e, wait);
        printf(" wait=%lu status=%lx error=%lu %llu ms\n", x, w.status, w.error, GetTickCount64() - a);
        if (!x && !w.error) { WINHTTP_PROXY_RESULT q = {}; e = WinHttpGetProxyResult(r, &q); printf("  result=%lu entries=%lu\n", e, q.cEntries);
            for (DWORD i = 0; i < q.cEntries; i++) printf("   proxy=%d bypass=%d scheme=%d [%ls] %u\n", q.pEntries[i].fProxy, q.pEntries[i].fBypass, q.pEntries[i].ProxyScheme, q.pEntries[i].pwszProxy ? q.pEntries[i].pwszProxy : L"(null)", q.pEntries[i].ProxyPort);
            WinHttpFreeProxyResult(&q); }
    } else printf("\n");
    a = GetTickCount64(); WinHttpCloseHandle(r); WinHttpCloseHandle(h); printf("  closed in %llu ms\n", GetTickCount64() - a);
    Sleep(100);
}
int wmain(int c, wchar_t **v)
{
    if (c > 3 && !wcscmp(v[1], L"ex")) { for (int n = 4; n < c; n++) ex(v[3], v[n], _wtoi(v[2])); return 0; }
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
