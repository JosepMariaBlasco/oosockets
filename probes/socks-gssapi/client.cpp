/* client.cpp: SOCKS5 with GSS-API (RFC 1961) as ooSockets would do it, with what
   the system has: its GSS-API library, loaded, or SSPI on Windows.
     client ADDRESS PORT [USER PASSWORD]     (the last two, Windows)
   Each line: ok or BAD. Exit: how many BAD.                                  */
#ifdef _WIN32
  #define SECURITY_WIN32
  #define WIN32_LEAN_AND_MEAN
  #define NOMINMAX
  #include <winsock2.h>
  #include <ws2tcpip.h>
  #include <windows.h>
  #include <security.h>
  #include <ntsecapi.h>
  typedef SOCKET sock;
#else
  #include <arpa/inet.h>
  #include <dlfcn.h>
  #include <netinet/in.h>
  #include <netinet/tcp.h>
  #include <signal.h>
  #include <sys/socket.h>
  #include <unistd.h>
  typedef int sock;
  #define closesocket close
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <chrono>
#include <mutex>
#include <string>
#include <thread>
typedef std::string S;
static sock fd;
static int bad = 0;
static S why;
#ifdef _WIN32
static const char *user = nullptr, *password = nullptr;
#endif
// One lock for both directions, as ooSockets would have it: OpenIndiana's
// library spoils what one thread unwraps while another wraps.
static std::mutex both; static bool locked = true;
struct Hold { bool held; Hold() : held(locked) { if (held) both.lock(); } ~Hold() { if (held) both.unlock(); } };
static void result(bool good, const S &what) { bad += !good; printf("%s %s%s%s\n", good ? "ok " : "BAD", what.c_str(), good ? "" : ": ", good ? "" : why.c_str()); fflush(stdout); }

#ifdef _WIN32
static CredHandle cred; static CtxtHandle ctx; static bool haveCred = false, haveCtx = false; static SecPkgContext_Sizes sizes; static unsigned long got;
static S hex(SECURITY_STATUS s) { char b[20]; sprintf(b, "%08lx", (unsigned long)s); return b; }
static std::wstring wide(const char *s) { return std::wstring(s, s + strlen(s)); }
static void fresh() { if (haveCtx) DeleteSecurityContext(&ctx); haveCtx = false; if (haveCred) FreeCredentialsHandle(&cred); haveCred = false; }
// 1 done, 0 more, -1 no
static int step(const S &service, const S &in, S &out)
{
    TimeStamp ts; SECURITY_STATUS s; wchar_t package[] = L"Kerberos";
    if (!haveCred)
    {
        std::wstring u = wide(user), p = wide(password), d = L"EXAMPLE.TEST"; SEC_WINNT_AUTH_IDENTITY_W id; memset(&id, 0, sizeof(id));
        id.User = (unsigned short *)&u[0]; id.UserLength = (unsigned long)u.size(); id.Password = (unsigned short *)&p[0]; id.PasswordLength = (unsigned long)p.size();
        id.Domain = (unsigned short *)&d[0]; id.DomainLength = (unsigned long)d.size(); id.Flags = SEC_WINNT_AUTH_IDENTITY_UNICODE;
        s = AcquireCredentialsHandleW(nullptr, package, SECPKG_CRED_OUTBOUND, nullptr, &id, nullptr, nullptr, &cred, &ts);
        if (s != SEC_E_OK) { why = "acquire " + hex(s); return -1; }
        haveCred = true;
    }
    SecBuffer ib = {(unsigned long)in.size(), SECBUFFER_TOKEN, (void *)in.data()}, ob = {0, SECBUFFER_TOKEN, nullptr};
    SecBufferDesc id = {SECBUFFER_VERSION, 1, &ib}, od = {SECBUFFER_VERSION, 1, &ob}; std::wstring target = wide(service.c_str());
    s = InitializeSecurityContextW(&cred, haveCtx ? &ctx : nullptr, &target[0], ISC_REQ_ALLOCATE_MEMORY | ISC_REQ_MUTUAL_AUTH | ISC_REQ_REPLAY_DETECT | ISC_REQ_SEQUENCE_DETECT | ISC_REQ_CONFIDENTIALITY | ISC_REQ_INTEGRITY,
        0, SECURITY_NATIVE_DREP, haveCtx ? &id : nullptr, 0, &ctx, &od, &got, &ts);
    out.clear(); if (ob.pvBuffer != nullptr) { out.assign((char *)ob.pvBuffer, ob.cbBuffer); FreeContextBuffer(ob.pvBuffer); }
    if (s < 0) { why = "initialize " + hex(s); return -1; }
    haveCtx = true; if (s == SEC_E_OK) QueryContextAttributesW(&ctx, SECPKG_ATTR_SIZES, &sizes);
    return s == SEC_I_CONTINUE_NEEDED ? 0 : 1;
}
static bool wrap(const S &in, bool conf, S &out)
{
    Hold hold;
    S all(sizes.cbSecurityTrailer + in.size() + sizes.cbBlockSize, '\0'); memcpy(&all[sizes.cbSecurityTrailer], in.data(), in.size());
    SecBuffer b[3] = {{sizes.cbSecurityTrailer, SECBUFFER_TOKEN, &all[0]}, {(unsigned long)in.size(), SECBUFFER_DATA, &all[sizes.cbSecurityTrailer]}, {sizes.cbBlockSize, SECBUFFER_PADDING, &all[sizes.cbSecurityTrailer + in.size()]}};
    SecBufferDesc d = {SECBUFFER_VERSION, 3, b}; SECURITY_STATUS s = EncryptMessage(&ctx, conf ? 0 : SECQOP_WRAP_NO_ENCRYPT, &d, 0);
    if (s != SEC_E_OK) { why = "encrypt " + hex(s); return false; }
    out.assign((char *)b[0].pvBuffer, b[0].cbBuffer); out.append((char *)b[1].pvBuffer, b[1].cbBuffer); out.append((char *)b[2].pvBuffer, b[2].cbBuffer); return true;
}
static bool unwrap(const S &in, S &out, bool &conf, unsigned *code = nullptr)
{
    Hold hold;
    S copy = in; SecBuffer b[2] = {{(unsigned long)copy.size(), SECBUFFER_STREAM, &copy[0]}, {0, SECBUFFER_DATA, nullptr}}; SecBufferDesc d = {SECBUFFER_VERSION, 2, b}; unsigned long q = 0;
    SECURITY_STATUS s = DecryptMessage(&ctx, &d, 0, &q); if (code) *code = (unsigned)s;
    if (s != SEC_E_OK) { why = "decrypt " + hex(s); return false; }
    out.assign((char *)b[1].pvBuffer, b[1].cbBuffer); conf = q != SECQOP_WRAP_NO_ENCRYPT; return true;
}
static unsigned limit(bool) { return 65535 - sizes.cbSecurityTrailer - sizes.cbBlockSize; }
static S about() { return "SSPI; flags " + hex((SECURITY_STATUS)got) + ", trailer " + std::to_string(sizes.cbSecurityTrailer) + ", block " + std::to_string(sizes.cbBlockSize); }
static S spn(const S &service, const S &host) { return service + "/" + host; }
#else
typedef uint32_t OM;
#if defined(__APPLE__) && defined(__x86_64__)
#pragma pack(push, 2)
#endif
struct Oid { OM length; void *elements; };
struct Buf { size_t length; void *value; };
#if defined(__APPLE__) && defined(__x86_64__)
#pragma pack(pop)
#endif
static OM (*import_name)(OM *, Buf *, Oid *, void **);
static OM (*init_sec_context)(OM *, void *, void **, void *, Oid *, OM, OM, void *, Buf *, Oid **, Buf *, OM *, OM *);
static OM (*delete_sec_context)(OM *, void **, Buf *);
static OM (*display_status)(OM *, OM, int, Oid *, OM *, Buf *);
static OM (*release_buffer)(OM *, Buf *);
static OM (*wrap_)(OM *, void *, int, OM, Buf *, int *, Buf *);
static OM (*unwrap_)(OM *, void *, Buf *, Buf *, int *, OM *);
static OM (*wrap_size_limit)(OM *, void *, int, OM, OM, OM *);
static S library; static void *ctx = nullptr, *name = nullptr; static OM got = 0;
static Oid krb5 = {9, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x02"};
static bool load()
{
    const char *names[] = {
#ifdef __APPLE__
        "/System/Library/Frameworks/GSS.framework/GSS", "/usr/lib/libgssapi_krb5.dylib",
#else
        "libgssapi_krb5.so.2", "libgssapi_krb5.so", "libgssapi.so.4", "libgssapi.so.3", "libgssapi.so.2", "libgssapi.so.1", "libgssapi.so", "libgss.so.1",
        "/usr/local/lib/libgssapi_krb5.so.2", "/usr/local/heimdal/lib/libgssapi.so", "/usr/local/lib/heimdal/libgssapi.so.3", "/usr/pkg/lib/libgssapi_krb5.so.2",
#endif
        nullptr};
    for (int i = 0; names[i]; i++)
    {
        void *l = dlopen(names[i], RTLD_NOW | RTLD_LOCAL); if (!l) continue; library = names[i];
        #define F(f, n) *(void **)&f = dlsym(l, n); if (!f) { printf("BAD %s has no %s\n", names[i], n); continue; }
        F(import_name, "gss_import_name") F(init_sec_context, "gss_init_sec_context") F(delete_sec_context, "gss_delete_sec_context") F(display_status, "gss_display_status")
        F(release_buffer, "gss_release_buffer") F(wrap_, "gss_wrap") F(unwrap_, "gss_unwrap") F(wrap_size_limit, "gss_wrap_size_limit")
        return true;
    }
    return false;
}
static S text(OM a, OM b)
{
    S r; char h[40]; snprintf(h, sizeof(h), "%x %x ", (unsigned)a, (unsigned)b); r = h;
    for (int k = 1; k <= 2; k++) { OM m, more = 0; Buf t = {0, nullptr}; if ((display_status(&m, k == 1 ? a : b, k, k == 1 ? nullptr : &krb5, &more, &t) >> 16) == 0) { r += S((char *)t.value, t.length) + "; "; release_buffer(&m, &t); } }
    return r;
}
static void fresh() { OM m; if (ctx) delete_sec_context(&m, &ctx, nullptr); ctx = nullptr; name = nullptr; }
static int step(const S &service, const S &in, S &out)
{
    static Oid host = {10, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x01\x04"}, principal = {10, (void *)"\x2a\x86\x48\x86\xf7\x12\x01\x02\x02\x01"};
    OM a, b; Buf o = {0, nullptr}, i = {in.size(), (void *)in.data()}; bool first = ctx == nullptr;
    for (int form = first ? 0 : 1; form < 2; form++)
    {
        if (first)
        {
            S n = service; if (form == 1) n[n.find('@')] = '/'; Buf t = {n.size(), (void *)n.data()};
            a = import_name(&b, &t, form == 0 ? &host : &principal, &name); if ((a >> 16) != 0) { why = "import " + text(a, b); if (form == 0) continue; return -1; }
        }
        a = init_sec_context(&b, nullptr, &ctx, name, &krb5, 2 | 4 | 8 | 16 | 32, 0, nullptr, first ? nullptr : &i, nullptr, &o, &got, nullptr);
        if (form == 0 && (a & 0xffff0000u) == 0x20000u) { ctx = nullptr; continue; }
        break;
    }
    out.assign((char *)o.value, o.length); if (o.value) release_buffer(&b, &o);
    if ((a >> 16) != 0) { why = "init " + text(a, b); return -1; }
    return (a & 1) != 0 ? 0 : 1;
}
static bool wrap(const S &in, bool conf, S &out)
{
    Hold hold;
    OM b; Buf i = {in.size(), (void *)in.data()}, o = {0, nullptr}; int did = -1; OM a = wrap_(&b, ctx, conf, 0, &i, &did, &o);
    if (a != 0) { why = "wrap " + text(a, b); return false; }
    out.assign((char *)o.value, o.length); release_buffer(&b, &o); if ((did != 0) != conf) { why = "wrap: enciphered " + std::to_string(did); return false; }
    return true;
}
static bool unwrap(const S &in, S &out, bool &conf, unsigned *code = nullptr)
{
    Hold hold;
    OM b, q; Buf i = {in.size(), (void *)in.data()}, o = {0, nullptr}; int did = -1; OM a = unwrap_(&b, ctx, &i, &o, &did, &q); if (code) *code = a;
    if (a != 0) { why = "unwrap " + text(a, b); if (o.value) release_buffer(&b, &o); return false; }
    out.assign((char *)o.value, o.length); if (o.value) release_buffer(&b, &o); conf = did != 0; return true;
}
static unsigned limit(bool conf) { OM b, n = 0; OM a = wrap_size_limit(&b, ctx, conf, 0, 65535, &n); if (a != 0) printf("BAD limit %s\n", text(a, b).c_str()); return n; }
static S about() { char h[40]; snprintf(h, sizeof(h), "; flags %x", (unsigned)got); return library + h; }
static S spn(const S &service, const S &host) { return service + "@" + host; }
#endif

static bool put(const S &s) { for (size_t i = 0; i < s.size(); ) { long r = (long)send(fd, s.data() + i, (int)(s.size() - i), 0); if (r <= 0) { why = "send"; return false; } i += (size_t)r; } return true; }
static bool get(void *p, size_t n) { char *c = (char *)p; while (n > 0) { long r = (long)recv(fd, c, (int)n, 0); if (r <= 0) { why = "closed"; return false; } c += r; n -= (size_t)r; } return true; }
static bool say(int type, const S &t) { if (t.size() > 65535) { why = "a frame too long"; return false; } S s; s += (char)1; s += (char)type; s += (char)(t.size() >> 8); s += (char)t.size(); return put(s + t); }
static bool hear(int type, S &t) { unsigned char h[4]; if (!get(h, 4)) return false; t.assign((size_t)(h[2] << 8 | h[3]), '\0'); if (h[0] != 1 || h[1] != type) { why = "type " + std::to_string(h[1]); return false; } return t.empty() || get(&t[0], t.size()); }
static S pattern(size_t n, unsigned seed) { S s(n, '\0'); for (size_t i = 0; i < n; i++) { seed = seed * 1103515245u + 12345u; s[i] = (char)(seed >> 16); } return s; }

static bool begin(const char *address, int port, const S &service)
{
    fresh(); fd = socket(AF_INET, SOCK_STREAM, 0); int one = 1; setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, (const char *)&one, sizeof(one));
    struct sockaddr_in a; memset(&a, 0, sizeof(a)); a.sin_family = AF_INET; a.sin_port = htons((unsigned short)port); inet_pton(AF_INET, address, &a.sin_addr);
    if (connect(fd, (struct sockaddr *)&a, sizeof(a)) != 0) { why = "connect"; return false; }
    unsigned char h[2]; if (!put(S("\5\1\1", 3)) || !get(h, 2) || h[1] != 1) { why = "method"; return false; }
    S in, out;
    for (;;) { int r = step(service, in, out); if (r < 0) return false; if (!out.empty() && !say(1, out)) return false; if (r == 1) return true; if (!hear(1, in)) return false; }
}

int main(int c, char **v)
{
    (void)c;
#ifdef _WIN32
    WSADATA w; WSAStartup(0x202, &w); user = v[3]; password = v[4];
#else
    signal(SIGPIPE, SIG_IGN); if (!load()) { puts("BAD no library"); return 1; }
#endif
    const char *address = v[1]; int port = atoi(v[2]);
    result(!begin(address, port, spn("nothere", "proxy.example.test")), "a service that Kerberos does not know: " + why); closesocket(fd);
    for (int run = 1; run <= 3; run++)          // the third: what need not work, a note
    {
        int level = run < 3 ? run : 2; locked = run < 3;
        S l = "level " + std::to_string(level) + (locked ? ", " : " without a lock, "), s, t; bool conf, want = level == 2; auto t0 = std::chrono::steady_clock::now();
        auto ms = [&] { long long n = std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now() - t0).count(); t0 = std::chrono::steady_clock::now(); return (double)n / 1000; };
        if (!begin(address, port, spn(level == 1 ? "socks" : "rcmd", "proxy.example.test"))) { result(false, l + "context"); continue; }
        if (level == 1) printf("%s\n", about().c_str());
        if (!wrap(S(1, (char)level), false, s) || !say(2, s) || !hear(2, s) || !unwrap(s, t, conf)) { result(false, l + "its negotiation"); continue; }
        result(t == S(1, (char)level) && !conf, l + "agreed, " + std::to_string((int)ms()) + " ms");
        unsigned most = limit(want); size_t longest = 0;
        if (!wrap(S("\5\1\0\1\1\2\3\4\0\120", 10), want, s) || !say(3, s) || !hear(3, s) || !unwrap(s, t, conf)) { result(false, l + "CONNECT"); continue; }
        result(t.size() == 10 && t[1] == 0 && conf == want, l + "CONNECT");
        size_t n[] = {0, 1, 7, 15, 16, 17, 1000, 4096, 65000, most}; bool good = true; S last, sizes_;
        for (size_t k : n)
        {
            S d = pattern(k, (unsigned)k + 1); if (k > most) continue;
#ifdef _WIN32
            if (k == 0) continue;               // see the end
#endif
            if (!wrap(d, want, s) || !say(3, s)) { good = false; why += " of " + std::to_string(k); break; }
            sizes_ += " " + std::to_string(k) + ":" + std::to_string(s.size()); longest = s.size(); if (want && k > 16 && s.find(d.substr(0, 16)) != S::npos) { good = false; why = "in clear"; }
            if (!hear(3, last) || !unwrap(last, t, conf) || t != d || conf != want) { good = false; why += " back of " + std::to_string(k); break; }
        }
        result(good, l + "sizes" + sizes_); if (!good) continue; (void)longest;
        unsigned code = 0; bool again = unwrap(last, t, conf, &code); char h[20]; snprintf(h, sizeof(h), "%x", code); result(!again, l + "a frame that comes twice: " + h);
        // two activities: one writes, the other reads, at once, without a lock of ours
        const int frames = 512; const size_t each = most < 65000 ? most : 65000; good = true; S whyIn; ms();
        std::thread reader([&] { S f, d; bool e; for (int k = 0; k < frames; k++) if (!hear(3, f) || !unwrap(f, d, e) || d.size() != each || d[each - 1] != (char)k) { good = false; whyIn = why + " at " + std::to_string(k); shutdown(fd, 2); return; } });
        S d = pattern(each, 9); for (int k = 0; k < frames && good; k++) { d[each - 1] = (char)k; if (!wrap(d, want, s) || !say(3, s)) break; }
        reader.join(); double took = ms(); why = whyIn; if (run == 3 && !good) { printf("note: %s32 MB there and back: %s\n", l.c_str(), why.c_str()); continue; }
        result(good, l + "32 MB there and back, " + std::to_string((int)took) + " ms");
        if (!good) continue;
        if (!wrap("spoilt here", want, s) || !say(3, s) || !hear(3, s)) { result(false, l + "one more"); continue; }
        s[s.size() / 2] = (char)(s[s.size() / 2] ^ 1); again = unwrap(s, t, conf, &code); snprintf(h, sizeof(h), "%x", code); result(!again, l + "a spoilt frame: " + h);
        if (run == 3) { why.clear(); bool e = wrap("", want, s) && say(3, s) && hear(3, s) && unwrap(s, t, conf); printf("note: an empty message, enciphered: %s\n", e ? "understood" : why.c_str()); }
        closesocket(fd);
    }
    printf("bad: %d\n", bad); return bad;
}
