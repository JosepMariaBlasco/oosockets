/* server.cpp: a SOCKS5 proxy that knows GSS-API only (RFC 1961), for messages.cpp:
   it goes nowhere, and sends back what comes after CONNECT, a frame for a
   frame. Linked with the library, on the machine that has the KDC.
     server PORT      (KRB5_KTNAME: the keytab)                              */
#if defined(__has_include)
  #if __has_include(<gssapi/gssapi.h>)
    #include <gssapi/gssapi.h>
  #else
    #include <gssapi.h>
  #endif
#endif
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <string>
typedef std::string S;
static int fd;
static gss_ctx_id_t ctx = GSS_C_NO_CONTEXT;
static void no(const char *what, OM_uint32 a = 0, OM_uint32 b = 0)
{
    printf("server: %s %x %x\n", what, (unsigned)a, (unsigned)b);
    for (int k = 1; a != 0 && k <= 2; k++)
    {
        OM_uint32 m, more = 0; gss_buffer_desc t;
        gss_display_status(&m, k == 1 ? a : b, k == 1 ? GSS_C_GSS_CODE : GSS_C_MECH_CODE, GSS_C_NO_OID, &more, &t);
        printf("server:   %.*s\n", (int)t.length, (char *)t.value);
    }
    fflush(stdout); _exit(1);
}
static void get(void *p, size_t n)
{
    char *c = (char *)p;
    while (n > 0) { ssize_t r = recv(fd, c, n, 0); if (r <= 0) _exit(0); c += r; n -= (size_t)r; }
}
static void put(const S &s)
{
    for (size_t i = 0; i < s.size(); ) { ssize_t r = send(fd, s.data() + i, s.size() - i, 0); if (r <= 0) _exit(0); i += (size_t)r; }
}
static S frame(int want)
{
    unsigned char h[4]; get(h, 4);
    if (h[0] != 1 || h[1] != want) no("not the frame that was due");
    S s((size_t)(h[2] << 8 | h[3]), '\0'); if (!s.empty()) get(&s[0], s.size());
    return s;
}
static void say(int type, const void *p, size_t n)
{
    S s; s += (char)1; s += (char)type; s += (char)(n >> 8); s += (char)n; s.append((const char *)p, n); put(s);
}
static S open_(const S &in, int *conf)
{
    OM_uint32 b; gss_buffer_desc i = {in.size(), (void *)in.data()}, o = GSS_C_EMPTY_BUFFER; gss_qop_t q;
    OM_uint32 a = gss_unwrap(&b, ctx, &i, &o, conf, &q);
    if (a != 0) no("unwrap", a, b);
    S s((const char *)o.value, o.length); gss_release_buffer(&b, &o); return s;
}
static void seal(int type, const S &in, int conf)
{
    OM_uint32 b; gss_buffer_desc i = {in.size(), (void *)in.data()}, o = GSS_C_EMPTY_BUFFER; int did = 0;
    OM_uint32 a = gss_wrap(&b, ctx, conf, GSS_C_QOP_DEFAULT, &i, &did, &o);
    if (a != 0 || did != conf || o.length > 65535) no("wrap", a, b);
    say(type, o.value, o.length); gss_release_buffer(&b, &o);
}
static void serve()
{
    unsigned char h[256]; get(h, 2); get(h + 2, h[1]); put(S("\5\1", 2));
    OM_uint32 a, b, flags = 0; gss_name_t who = GSS_C_NO_NAME;
    do
    {
        S t = frame(1); gss_buffer_desc i = {t.size(), (void *)t.data()}, o = GSS_C_EMPTY_BUFFER;
        a = gss_accept_sec_context(&b, &ctx, GSS_C_NO_CREDENTIAL, &i, GSS_C_NO_CHANNEL_BINDINGS, &who, NULL, &o, &flags, NULL, NULL);
        if ((a >> 16) != 0) no("accept", a, b);
        if (a == GSS_S_CONTINUE_NEEDED || o.length > 0) say(1, o.value, o.length);
    } while (a == GSS_S_CONTINUE_NEEDED);
    gss_buffer_desc n = GSS_C_EMPTY_BUFFER; gss_display_name(&b, who, &n, NULL);
    int conf; S l = open_(frame(2), &conf); int level = l.size() == 1 ? l[0] : -1;
    printf("server: %.*s, flags %x, level %d (its message %s)\n", (int)n.length, (char *)n.value, (unsigned)flags, level, conf ? "enciphered" : "signed"); fflush(stdout);
    if (level != 1 && level != 2) no("which level?");
    seal(2, l, 0);
    S r = open_(frame(3), &conf); if (r.size() < 4 || r[1] != 1) no("not CONNECT");
    if (conf != (level == 2)) no("not at the level agreed");
    seal(3, S("\5\0\0\1\0\0\0\0\0\0", 10), level == 2);
    for (;;)
    {
        S d = open_(frame(3), &conf); if (conf != (level == 2)) no("not at the level agreed");
        seal(3, d, level == 2);
    }
}
int main(int, char **v)
{
    signal(SIGCHLD, SIG_IGN); signal(SIGPIPE, SIG_IGN);
    int s = socket(AF_INET, SOCK_STREAM, 0), one = 1; setsockopt(s, SOL_SOCKET, SO_REUSEADDR, (char *)&one, sizeof(one));
    struct sockaddr_in a; memset(&a, 0, sizeof(a)); a.sin_family = AF_INET; a.sin_port = htons((unsigned short)atoi(v[1]));
    if (bind(s, (struct sockaddr *)&a, sizeof(a)) != 0 || listen(s, 9) != 0) { perror("bind"); return 1; }
    for (;;)
    {
        fd = accept(s, NULL, NULL); if (fd < 0) continue;
        if (fork() == 0) { close(s); setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, (char *)&one, sizeof(one)); serve(); }
        close(fd);
    }
}
