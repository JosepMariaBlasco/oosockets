/* auth.cpp: src/proxyauth.h on its own, on every system, against a Kerberos
   server (kdc.sh's, or win-kdc.sh's); on Windows also NTLM, with this process
   as the proxy (AcceptSecurityContext).
     auth kerberos ticket|none      (KRB5_CONFIG and KRB5CCNAME: units.sh)
     auth windows                   the account probeana, password Secret-9test
     auth windows-kerberos
   Each line: ok or BAD, what was tried and what came. Exit: how many BAD.   */
#ifdef _WIN32
  #define SECURITY_WIN32
  #define WIN32_LEAN_AND_MEAN
  #define NOMINMAX
  #include <windows.h>
  #include <security.h>
  #include <bcrypt.h>
  #ifdef _MSC_VER
    #pragma comment(lib, "bcrypt.lib")
  #endif
#endif
#include "../../src/digest.h"
#include "../../src/proxyauth.h"
#include <chrono>
#include <stdio.h>
#include <string>
using namespace proxyauth;

static int bad = 0;

static Settings settings(const char *user, const char *password, const char *domain = "", const char *host = "proxy.example.test", bool ntlm = false)
{
    Settings s;
    s.ntlm = ntlm;
    s.loggedOn = user == nullptr;
    s.user = user == nullptr ? "" : user;
    s.password = password;
    s.domain = domain;
    s.host = host;
    s.random = "12345678";
    return s;
}

// expected: 'y' a token, 'n' none, 'd' none, and the password was refused
static void kerberos(const char *title, const Settings &s, char expected)
{
    Logon l(s);
    auto t0 = std::chrono::steady_clock::now();
    Answer a = l.step("");
    long long ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - t0).count();
    char got = a.status != Answer::NO ? 'y' : a.denied ? 'd' : 'n';
    bool good = got == expected || (expected == '?' && got != 'y');
    if (got == 'y')
    {
        // SPNEGO's framing, and Kerberos inside it
        good = good && a.token.size() > 100 && a.token[0] == 0x60 && a.token.find(std::string("\x2a\x86\x48\x86\xf7\x12\x01\x02\x02", 9)) != std::string::npos;
    }
    bad += !good;
    printf("%s %s: %c, %u bytes, %s, %lld ms%s%s\n", good ? "ok " : "BAD", title, got, (unsigned)a.token.size(),
           a.status == Answer::MORE ? "an answer expected" : "complete", ms, a.text.empty() ? "" : "; ", a.text.c_str());
    fflush(stdout);
}

#ifdef _WIN32
static void ntlm(const char *title, const Settings &s, const char *binding, bool expected)
{
    Logon l(s);
    CredHandle cred;
    CtxtHandle ctx;
    TimeStamp ts;
    wchar_t package[] = L"NTLM";
    AcquireCredentialsHandleW(0, package, SECPKG_CRED_INBOUND, 0, 0, 0, 0, &cred, &ts);
    std::string bound;
    if (*binding)
    {
        SEC_CHANNEL_BINDINGS b = {};
        b.cbApplicationDataLength = (ULONG)strlen(binding);
        b.dwApplicationDataOffset = sizeof b;
        bound = std::string((char *)&b, sizeof b) + binding;
    }
    std::string in, why;
    bool have = false, good = false;
    for (int i = 0; i < 4; i++)
    {
        Answer a = l.step(in);
        if (a.status == Answer::NO) { why = "client: " + a.text; break; }
        SecBuffer ib[2] = {{(ULONG)a.token.size(), SECBUFFER_TOKEN, &a.token[0]}, {(ULONG)bound.size(), SECBUFFER_CHANNEL_BINDINGS, &bound[0]}};
        SecBufferDesc id = {SECBUFFER_VERSION, bound.empty() ? 1u : 2u, ib};
        SecBuffer ob = {0, SECBUFFER_TOKEN, 0};
        SecBufferDesc od = {SECBUFFER_VERSION, 1, &ob};
        ULONG at;
        SECURITY_STATUS st = AcceptSecurityContext(&cred, have ? &ctx : 0, &id, ASC_REQ_ALLOCATE_MEMORY | ASC_REQ_CONNECTION, SECURITY_NATIVE_DREP, &ctx, &od, &at, &ts);
        if (st < 0) { why = "proxy: " + sspiText(st); break; }
        have = true;
        in.assign((char *)ob.pvBuffer, ob.cbBuffer);
        if (st == SEC_E_OK) { good = true; break; }
    }
    bad += good != expected;
    printf("%s %s: %s\n", good == expected ? "ok " : "BAD", title, good ? "accepted" : why.c_str());
    fflush(stdout);
}
#endif

#ifndef _WIN32
// The proxy's part, with the same library and the proxy's keytab (KRB5_KTNAME):
// it takes the token, and its answer is checked here; spoilt, it is refused.
static void checked(const char *title, Settings s, const char *theirs, bool taken, bool spoil, const char *who = "ana@EXAMPLE.TEST")
{
    OM (*accept)(OM *, void **, void *, Buf *, Binding *, void **, Oid **, Buf *, OM *, OM *, void **) = nullptr;
    void *lib = nullptr;
    for (const char *n : {"/System/Library/Frameworks/GSS.framework/GSS", "libgssapi_krb5.so.2", "libgssapi_krb5.so", "libgssapi.so.4",
                          "libgssapi.so.3", "libgssapi.so.2", "libgssapi.so.1", "libgssapi.so", "libgss.so.1",
                          "/usr/local/lib/libgssapi_krb5.so.2", "/usr/local/heimdal/lib/libgssapi.so", "/usr/local/lib/heimdal/libgssapi.so.3"})
    {
        lib = lib == nullptr ? dlopen(n, RTLD_NOW | RTLD_LOCAL) : lib;
    }
    if (lib == nullptr || !gssFunction(lib, "gss_accept_sec_context", accept))
    {
        printf("--  %s: no gss_accept_sec_context\n", title);
        return;
    }
    Logon l(s);
    Answer a = l.step("");
    // the token inside the NegTokenInit: the last of its parts
    size_t at = a.token.find(std::string("\x60", 1), 1);
    while (at != std::string::npos && a.token.compare(at, 1, "\x60") == 0)
    {
        size_t p = at;
        unsigned char tag;
        std::string v;
        if (tlv(a.token, p, tag, v) && p == a.token.size()) break;
        at = a.token.find('\x60', at + 1);
    }
    std::string inner = at == std::string::npos ? "" : a.token.substr(at), bound = theirs;
    Buf in = {inner.size(), &inner[0]}, out = {0, nullptr};
    Binding b;
    memset(&b, 0, sizeof b);
    b.data.length = bound.size();
    b.data.value = &bound[0];
    OM minor = 0, major;
    void *ctx = nullptr, *source = nullptr;
    major = accept(&minor, &ctx, nullptr, &in, bound.empty() ? nullptr : &b, &source, nullptr, &out, nullptr, nullptr, nullptr);
    bool ok = (major >> 16) == 0, good = ok == taken;
    std::string text = ok ? "taken" : "not taken";
    if (ok && taken)
    {
        std::string reply((const char *)out.value, out.length);
        if (spoil && !reply.empty()) reply[reply.size() - 3] ^= 0x55;
        // in a NegTokenResp: accept-completed, and the token
        Answer c = l.step(der(0xA1, der(0x30, der(0xA0, std::string("\x0a\x01\x00", 3)) + der(0xA2, der(0x04, reply)))));
        good = !reply.empty() && (spoil ? c.status == Answer::NO : c.status == Answer::DONE && c.token.empty());
        OM (*display)(OM *, void *, Buf *, Oid **) = nullptr;
        Buf n = {0, nullptr};
        if (gssFunction(lib, "gss_display_name", display) && source != nullptr) display(&minor, source, &n, nullptr);
        std::string user((const char *)n.value, n.length);
        good = good && user == who;
        text += ", " + user + ", an answer of " + std::to_string(reply.size()) + " bytes " + (c.status == Answer::DONE ? "right" : "refused: " + c.text);
    }
    bad += !good;
    printf("%s %s: %s\n", good ? "ok " : "BAD", title, text.c_str());
    fflush(stdout);
}
#endif

int main(int argc, char **argv)
{
    setvbuf(stdout, nullptr, _IONBF, 0);
    std::string what = argc > 1 ? argv[1] : "";
    if (what == "kerberos")
    {
        bool ticket = argc > 2 && std::string(argv[2]) == "ticket", takes = true;
#ifndef _WIN32
        takes = gssLibrary().acquire_cred_with_password != nullptr;    // not FreeBSD 14
        printf("a library: %d; it takes a password: %d\n", gssLibrary().loaded, takes);
#endif
        char yes = takes ? 'y' : 'n', denied = takes ? 'd' : 'n';
        Settings s = settings(nullptr, "");
        kerberos("the user logged on", s, ticket ? 'y' : 'n');
        s.binding = "tls-server-end-point:0123456789";
        kerberos("the user logged on, bound", s, ticket ? 'y' : 'n');
#ifndef _WIN32
        if (ticket)
        {
            checked("the proxy's answer", settings(nullptr, ""), "", true, false);
            checked("the proxy's answer, spoilt", settings(nullptr, ""), "", true, true);
            checked("bound", s, "tls-server-end-point:0123456789", true, false);
#ifndef __APPLE__                                    // its acceptor does not look at them
            checked("bound to another", s, "tls-server-end-point:9999999999", false, false);
#endif
        }
#endif
        kerberos("a password", settings("ana", "secret-test"), yes);
#ifndef _WIN32
        if (ticket && takes) checked("a password, the proxy's answer", settings("ana", "secret-test"), "", true, false);
        if (ticket && takes) checked("another user's password", settings("eva", "secret-test"), "", true, false, "eva@EXAMPLE.TEST");
        if (ticket) checked("the user logged on, after it", settings(nullptr, ""), "", true, false);
#endif
        kerberos("a password, ana@example.test", settings("ana@example.test", "secret-test"), yes);
        kerberos("a password, example.test\\ana", settings("ana", "secret-test", "example.test"), yes);
        kerberos("a wrong password", settings("ana", "wrong"), denied);
        kerberos("a locked account", settings("lena", "secret-test"), denied);
        kerberos("an expired account", settings("olga", "secret-test"), denied);
        kerberos("an expired password", settings("paul", "secret-test"), denied);
        kerberos("a user it does not know", settings("nobody", "wrong"), 'n');
        kerberos("a proxy it does not know", settings("ana", "secret-test", "", "other.example.test"), 'n');
        kerberos("an address", settings("ana", "secret-test", "", "127.0.0.1"), 'n');
        // the password's tickets are not left for the user logged on
        if (!ticket) kerberos("the user logged on, after the passwords", settings(nullptr, ""), 'n');
    }
#ifdef _WIN32
    if (what == "windows-kerberos")
    {
        kerberos("a password, ana@EXAMPLE.TEST", settings("ana@EXAMPLE.TEST", "secret-test"), 'y');
        kerberos("a password, EXAMPLE.TEST\\ana", settings("ana", "secret-test", "EXAMPLE.TEST"), 'y');
        kerberos("a wrong password", settings("ana", "wrong", "EXAMPLE.TEST"), 'd');
        kerberos("a locked account", settings("lena", "secret-test", "EXAMPLE.TEST"), 'd');
        kerberos("an expired account", settings("olga", "secret-test", "EXAMPLE.TEST"), 'd');
        kerberos("an expired password, as an unknown user", settings("paul", "secret-test", "EXAMPLE.TEST"), 'n');
        kerberos("a proxy it does not know", settings("ana", "secret-test", "EXAMPLE.TEST", "other.example.test"), 'n');
    }
    if (what == "windows")
    {
        kerberos("Kerberos, the user logged on, in no domain", settings(nullptr, ""), 'n');
        kerberos("Kerberos, a user of this machine", settings("probeana", "Secret-9test"), 'n');
        Settings s = settings(nullptr, "", "", "localhost", true);
        ntlm("NTLM, the user logged on", s, "", true);
        s = settings("probeana", "Secret-9test", "", "localhost", true);
        ntlm("NTLM, a user", s, "", true);
        s.binding = "tls-server-end-point:0123";
        ntlm("NTLM, a user, bound", s, "tls-server-end-point:0123", true);
        ntlm("NTLM, a user, bound to another", s, "tls-server-end-point:4567", false);
        s.binding = "";
        s.password = "wrong";
        ntlm("NTLM, a wrong password", s, "", false);
    }
#endif
    printf("%d not as expected\n", bad);
    return bad;
}
