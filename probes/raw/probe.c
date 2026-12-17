/* What each system allows of raw sockets and of an ICMP echo, with and      */
/* without administrator's rights (P12). Plain C, no ooSockets.              */
/*                                                                           */
/*   probe [host...]   as root: the raw sockets' part, then, in a process    */
/*                     without rights, the other one; else the second only.  */
/*   The hosts are asked for an echo, and over TCP port 7, besides the       */
/*   loopback addresses and 192.0.2.1 (nobody: RFC 5737).                    */
#if defined(__sun)
#define __EXTENSIONS__ 1
#endif
#if defined(__APPLE__)
#define _DARWIN_C_SOURCE 1
#endif
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#define _CRT_SECURE_NO_WARNINGS
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <iphlpapi.h>
#include <icmpapi.h>
#define ERR WSAGetLastError()
#define CLOSE closesocket
#define MS() ((double)GetTickCount64())
typedef SOCKET sock_t;
#define BAD(s) ((s) == INVALID_SOCKET)
#else
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/select.h>
#include <sys/wait.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <grp.h>
#include <signal.h>
#define ERR errno
#define CLOSE close
typedef int sock_t;
#define BAD(s) ((s) < 0)
static double MS(void)
{ struct timeval t; gettimeofday(&t, NULL); return t.tv_sec * 1000.0 + t.tv_usec / 1000.0; }
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define PAYLOAD "ooSockets probe."

static const char *why(int e)
{
    static char b[2][200]; static int k; k = !k;
#ifdef _WIN32
    char t[160] = "";
    FormatMessageA(FORMAT_MESSAGE_FROM_SYSTEM, NULL, e, 0, t, sizeof t, NULL);
    t[strcspn(t, "\r\n")] = 0;
    sprintf(b[k], "error %d (%s)", e, t);
#else
    sprintf(b[k], "errno %d (%s)", e, strerror(e));
#endif
    return b[k];
}

typedef struct { struct sockaddr_storage a; socklen_t n; } addr_t;

static int address(const char *host, int port, addr_t *r)
{
    struct addrinfo h, *l; char p[8];
    memset(&h, 0, sizeof h); h.ai_flags = AI_NUMERICHOST; h.ai_socktype = SOCK_DGRAM;
    sprintf(p, "%d", port);
    if (getaddrinfo(host, p, &h, &l)) return 0;
    memcpy(&r->a, l->ai_addr, l->ai_addrlen); r->n = (socklen_t) l->ai_addrlen;
    freeaddrinfo(l); return 1;
}

static int readable(sock_t s, int ms, int out)
{
    fd_set r, x; struct timeval t;
    FD_ZERO(&r); FD_SET(s, &r); FD_ZERO(&x); FD_SET(s, &x);
    t.tv_sec = ms / 1000; t.tv_usec = ms % 1000 * 1000;
    return select((int) s + 1, out ? NULL : &r, out ? &r : NULL, &x, &t);
}

static unsigned short sum(const unsigned char *p, int n)
{
    unsigned long s = 0; int i;
    for (i = 0; i + 1 < n; i += 2) s += p[i] << 8 | p[i + 1];
    if (n & 1) s += p[n - 1] << 8;
    while (s >> 16) s = (s & 0xffff) + (s >> 16);
    return (unsigned short) ~s;
}

static int echo(unsigned char *b, int v6, int id, int seq)
{
    int n = 8 + (int) strlen(PAYLOAD); unsigned short c;
    memset(b, 0, 8); b[0] = v6 ? 128 : 8;
    b[4] = id >> 8; b[5] = id & 255; b[6] = seq >> 8; b[7] = seq & 255;
    memcpy(b + 8, PAYLOAD, strlen(PAYLOAD));
    if (!v6) { c = sum(b, n); b[2] = c >> 8; b[3] = c & 255; }
    return n;                     /* IPv6: the system makes the checksum */
}

static void nameOf(addr_t *a, char *h)
{ if (getnameinfo((struct sockaddr *) &a->a, a->n, h, 80, NULL, 0, NI_NUMERICHOST)) strcpy(h, "?"); }

/* prints what arrives in ms milliseconds; the number of packets             */
static int show(sock_t s, int ms, const char *what)
{
    static unsigned char b[70000]; double end = MS() + ms; int k = 0, n, i;
    while (k < 6 && readable(s, (int) (end - MS() > 0 ? end - MS() : 0), 0) > 0)
    {
        addr_t f; char h[80]; f.n = sizeof f.a;
        n = (int) recvfrom(s, (char *) b, sizeof b, 0, (struct sockaddr *) &f.a, &f.n);
        if (n < 0) { printf("      %s: recvfrom: %s\n", what, why(ERR)); break; }
        nameOf(&f, h); k++;
        printf("      %s: %d bytes from %s:", what, n, h);
        for (i = 0; i < n && i < 32; i++) printf("%s%02x", i % 4 ? "" : " ", b[i]);
        printf("\n");
        if (end - MS() <= 0) break;
    }
    if (!k) printf("      %s: nothing in %d ms\n", what, ms);
    return k;
}

static void pingWith(int type, const char *host, int ms)
{
    addr_t a; sock_t s; unsigned char b[64]; int n, v6; double t;
    const char *k = type == SOCK_RAW ? "SOCK_RAW" : "SOCK_DGRAM";
    if (!address(host, 0, &a)) { printf("    %s: no address\n", host); return; }
    v6 = a.a.ss_family == AF_INET6;
    s = socket(a.a.ss_family, type, v6 ? IPPROTO_ICMPV6 : IPPROTO_ICMP);
    if (BAD(s)) { printf("    %s %s: socket: %s\n", k, host, why(ERR)); return; }
    n = echo(b, v6, 0x4f4f, 1); t = MS();
    if (sendto(s, (char *) b, n, 0, (struct sockaddr *) &a.a, a.n) < 0)
        printf("    %s %s: open; sendto: %s\n", k, host, why(ERR));
    else
    { printf("    %s %s: open, sent id 4f4f\n", k, host); show(s, ms, "got");
      printf("      (%.1f ms)\n", MS() - t); }
    CLOSE(s);
}

static void tcp7(const char *host, int ms)
{
    addr_t a; sock_t s; int e = 0; socklen_t l = sizeof e; double t = MS();
    if (!address(host, 7, &a)) { printf("    TCP 7 %s: no address\n", host); return; }
    s = socket(a.a.ss_family, SOCK_STREAM, 0);
    if (BAD(s)) { printf("    TCP 7 %s: socket: %s\n", host, why(ERR)); return; }
#ifdef _WIN32
    { u_long on = 1; ioctlsocket(s, FIONBIO, &on); }
#else
    fcntl(s, F_SETFL, O_NONBLOCK);
#endif
    if (connect(s, (struct sockaddr *) &a.a, a.n) == 0) e = 0;
    else
    {
        e = ERR;
#ifdef _WIN32
        if (e == WSAEWOULDBLOCK)
#else
        if (e == EINPROGRESS)
#endif
        {
            if (readable(s, ms, 1) <= 0) { printf("    TCP 7 %s: no answer in %.0f ms\n", host, MS() - t); CLOSE(s); return; }
            getsockopt(s, SOL_SOCKET, SO_ERROR, (char *) &e, &l);
        }
    }
    printf("    TCP 7 %s: %s, %.1f ms\n", host, e ? why(e) : "connected", MS() - t);
    CLOSE(s);
}

/* a datagram to a port nobody has: "port unreachable" comes back as an error */
static void udpClosed(const char *host, int ms)
{
    addr_t a; sock_t s; char c; double t = MS(); int r;
    if (!address(host, 33434, &a)) return;
    s = socket(a.a.ss_family, SOCK_DGRAM, 0);
    if (BAD(s)) { printf("    UDP 33434 %s: socket: %s\n", host, why(ERR)); return; }
    if (connect(s, (struct sockaddr *) &a.a, a.n) < 0 || send(s, "x", 1, 0) < 0)
    { printf("    UDP 33434 %s: %s\n", host, why(ERR)); CLOSE(s); return; }
    if (readable(s, ms, 0) <= 0) printf("    UDP 33434 %s: no answer in %.0f ms\n", host, MS() - t);
    else { r = (int) recv(s, &c, 1, 0);
           printf("    UDP 33434 %s: %s, %.1f ms\n", host, r < 0 ? why(ERR) : "a datagram", MS() - t); }
    CLOSE(s);
}

static void opens(const char *t, int family, int type, int proto)
{
    sock_t s = socket(family, type, proto);
    printf("    %s: %s\n", t, BAD(s) ? why(ERR) : "opens");
    if (!BAD(s)) CLOSE(s);
}

/* two unprivileged sockets: does the second get the first's answer?         */
static void twoSockets(void)
{
    sock_t a = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP), b = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP);
    addr_t l; unsigned char m[64]; int n;
    if (!BAD(a) && !BAD(b) && address("127.0.0.1", 0, &l))
    {
        printf("    two SOCK_DGRAM sockets, A sends id 4141, B sends id 4242:\n");
        n = echo(m, 0, 0x4141, 1); sendto(a, (char *) m, n, 0, (struct sockaddr *) &l.a, l.n);
        n = echo(m, 0, 0x4242, 1); sendto(b, (char *) m, n, 0, (struct sockaddr *) &l.a, l.n);
        show(a, 300, "A"); show(b, 300, "B");
    }
    if (!BAD(a)) CLOSE(a);
    if (!BAD(b)) CLOSE(b);
}

#ifdef _WIN32
static void icmpApi(const char *host, int ms)
{
    addr_t a; char out[512]; DWORD n; double t = MS(); HANDLE h, ev = CreateEvent(NULL, TRUE, FALSE, NULL);
    if (!address(host, 0, &a)) return;
    if (a.a.ss_family == AF_INET)
    {
        h = IcmpCreateFile();
        if (h == INVALID_HANDLE_VALUE) { printf("    IcmpCreateFile: %s\n", why(GetLastError())); return; }
        n = IcmpSendEcho2(h, ev, NULL, NULL, ((struct sockaddr_in *) &a.a)->sin_addr.s_addr,
                          PAYLOAD, 16, NULL, out, sizeof out, ms);
    }
    else
    {
        struct sockaddr_in6 from; memset(&from, 0, sizeof from); from.sin6_family = AF_INET6;
        h = Icmp6CreateFile();
        if (h == INVALID_HANDLE_VALUE) { printf("    Icmp6CreateFile: %s\n", why(GetLastError())); return; }
        n = Icmp6SendEcho2(h, ev, NULL, NULL, &from, (struct sockaddr_in6 *) &a.a,
                           PAYLOAD, 16, NULL, out, sizeof out, ms);
    }
    if (!n && GetLastError() != ERROR_IO_PENDING) printf("    IcmpSendEcho2 %s: %s\n", host, why(GetLastError()));
    else
    {
        DWORD w = WaitForSingleObject(ev, ms + 2000);
        if (a.a.ss_family == AF_INET)
        { n = IcmpParseReplies(out, sizeof out);
          printf("    IcmpSendEcho2 %s: wait %lu, %lu replies, status %lu, error %lu, %.0f ms\n", host, w, n,
                 ((ICMP_ECHO_REPLY *) out)->Status, n ? 0 : GetLastError(), MS() - t); }
        else
        { n = Icmp6ParseReplies(out, sizeof out);
          printf("    Icmp6SendEcho2 %s: wait %lu, %lu replies, status %lu, error %lu, %.0f ms\n", host, w, n,
                 ((ICMPV6_ECHO_REPLY *) out)->Status, n ? 0 : GetLastError(), MS() - t); }
    }
    IcmpCloseHandle(h);
    /* given up before its time: does closing the handle wait?               */
    if (a.a.ss_family == AF_INET && !strcmp(host, "192.0.2.1"))
    {
        static char keep[512];
        h = IcmpCreateFile(); ResetEvent(ev); t = MS();
        IcmpSendEcho2(h, ev, NULL, NULL, ((struct sockaddr_in *) &a.a)->sin_addr.s_addr, PAYLOAD, 16, NULL, keep, sizeof keep, 5000);
        Sleep(100); IcmpCloseHandle(h);
        printf("    IcmpCloseHandle after 100 ms of an echo of 5000 ms: back at %.0f ms, event %lu\n",
               MS() - t, WaitForSingleObject(ev, 0));
    }
}
#endif

#ifndef _WIN32
/* the system's own ping, run by a user without rights: its result, and      */
/* whether it can be stopped from here                                       */
static void systemPing(const char *host, int ms)
{
    int v6 = strchr(host, ':') != NULL, st = 0, k; double t = MS(); pid_t p;
    const char *a[8]; int n = 0;
#if defined(__sun)
    a[n++] = "/usr/sbin/ping"; a[n++] = "-n"; if (v6) { a[n++] = "-A"; a[n++] = "inet6"; }
    a[n++] = host; a[n++] = "1";
#else
#if defined(__linux__)
    a[n++] = "/bin/ping";
#else
    a[n++] = v6 ? "/sbin/ping6" : "/sbin/ping";
#endif
    a[n++] = "-n"; a[n++] = "-c"; a[n++] = "1"; a[n++] = host;
#endif
    a[n] = NULL;
    p = fork();
    if (p == 0)
    { int z = open("/dev/null", O_RDWR); dup2(z, 0); dup2(z, 1); dup2(z, 2);
      execv(a[0], (char **) a); _exit(127); }
    while ((k = waitpid(p, &st, WNOHANG)) == 0 && MS() - t < ms) usleep(1000);
    if (k == p) printf("    %s %s: ended by itself, %s %d, %.1f ms\n", a[0], host,
                       WIFEXITED(st) ? "exit code" : "signal", WIFEXITED(st) ? WEXITSTATUS(st) : WTERMSIG(st), MS() - t);
    else
    { k = kill(p, SIGKILL); printf("    %s %s: running after %d ms; kill: %s\n", a[0], host, ms, k ? why(errno) : "taken");
      if (!k) waitpid(p, &st, 0); }
}
#endif

static void unprivileged(int n, char **hosts)
{
    int i;
#ifndef _WIN32
    printf("\nWITHOUT RIGHTS (uid %d)\n", (int) geteuid());
#else
    printf("\nWITHOUT RIGHTS\n");
#endif
    printf("  sockets\n");
    opens("SOCK_RAW ICMP",     AF_INET,  SOCK_RAW,   IPPROTO_ICMP);
    opens("SOCK_RAW ICMPv6",   AF_INET6, SOCK_RAW,   IPPROTO_ICMPV6);
    opens("SOCK_RAW 253",      AF_INET,  SOCK_RAW,   253);
    opens("SOCK_DGRAM ICMP",   AF_INET,  SOCK_DGRAM, IPPROTO_ICMP);
    opens("SOCK_DGRAM ICMPv6", AF_INET6, SOCK_DGRAM, IPPROTO_ICMPV6);
    printf("  echo\n");
    pingWith(SOCK_DGRAM, "127.0.0.1", 300); pingWith(SOCK_DGRAM, "::1", 300);
    pingWith(SOCK_DGRAM, "192.0.2.1", 1000);
    for (i = 0; i < n; i++) pingWith(SOCK_DGRAM, hosts[i], 1000);
    twoSockets();
#ifndef _WIN32
    systemPing("127.0.0.1", 1500); systemPing("::1", 1500); systemPing("192.0.2.1", 1500);
    for (i = 0; i < n; i++) systemPing(hosts[i], 1500);
#else
    pingWith(SOCK_RAW, "127.0.0.1", 300); pingWith(SOCK_RAW, "::1", 300);
    icmpApi("127.0.0.1", 1000); icmpApi("::1", 1000); icmpApi("192.0.2.1", 1000);
    for (i = 0; i < n; i++) icmpApi(hosts[i], 1000);
#endif
    printf("  other ways\n");
    tcp7("127.0.0.1", 3000); tcp7("::1", 3000); tcp7("192.0.2.1", 3000);
    for (i = 0; i < n; i++) tcp7(hosts[i], 3000);
    udpClosed("127.0.0.1", 1000); udpClosed("::1", 1000); udpClosed("192.0.2.1", 1000);
    for (i = 0; i < n; i++) udpClosed(hosts[i], 1000);
    fflush(stdout);
}

static sock_t rawSock(int family, int proto, const char *bindTo)
{
    sock_t s = socket(family, SOCK_RAW, proto); addr_t a;
    if (BAD(s)) { printf("    protocol %d: socket: %s\n", proto, why(ERR)); return s; }
    if (bindTo && address(bindTo, 0, &a) && bind(s, (struct sockaddr *) &a.a, a.n) < 0)
        printf("    protocol %d: bind %s: %s\n", proto, bindTo, why(ERR));
    return s;
}

static void between(const char *host)
{
    addr_t a; sock_t r, s; int size, lo, hi, round, buf = 200000;
    static char big[65536];
    address(host, 0, &a);
    printf("  protocol 253, \"hello\" to %s\n", host);
    r = rawSock(a.a.ss_family, 253, host); s = rawSock(a.a.ss_family, 253, NULL);
    if (BAD(r) || BAD(s)) return;
    if (sendto(s, "hello", 5, 0, (struct sockaddr *) &a.a, a.n) < 0) printf("      sendto: %s\n", why(ERR));
    show(r, 300, "receiver"); show(s, 100, "sender, not bound");
    for (round = 0; round < 2; round++)
    {
        for (lo = 0, hi = 65536; hi - lo > 1; )
        {
            size = (lo + hi) / 2;
            if (sendto(s, big, size, 0, (struct sockaddr *) &a.a, a.n) == size) lo = size; else hi = size;
        }
        sendto(s, big, hi, 0, (struct sockaddr *) &a.a, a.n);
        printf("      the largest taken%s: %d bytes (one more: %s)\n", round ? ", SO_SNDBUF 200000" : "", lo, why(ERR));
        if (setsockopt(s, SOL_SOCKET, SO_SNDBUF, (char *) &buf, sizeof buf)) printf("      SO_SNDBUF: %s\n", why(ERR));
    }
    CLOSE(r); CLOSE(s);
}

/* IP_HDRINCL: the header is the program's. Which byte order for the length? */
static void header(int hostOrder, const char *source)
{
    sock_t r, s; addr_t a, f; unsigned char b[40]; unsigned short len = 25; int on = 1;
    address("127.0.0.1", 0, &a);
    printf("  IP_HDRINCL, length in %s order, source %s\n", hostOrder ? "the machine's" : "network", source);
    r = rawSock(AF_INET, 253, "127.0.0.1"); s = rawSock(AF_INET, 253, NULL);
    if (BAD(r) || BAD(s)) return;
    if (setsockopt(s, IPPROTO_IP, IP_HDRINCL, (char *) &on, sizeof on) < 0) printf("      setsockopt: %s\n", why(ERR));
    memset(b, 0, sizeof b); b[0] = 0x45; b[8] = 64; b[9] = 253;
    if (hostOrder) memcpy(b + 2, &len, 2); else b[3] = 25;
    address(source, 0, &f);
    memcpy(b + 12, &((struct sockaddr_in *) &f.a)->sin_addr, 4);
    memcpy(b + 16, &((struct sockaddr_in *) &a.a)->sin_addr, 4);
    memcpy(b + 20, "hello", 5);
    if (sendto(s, (char *) b, 25, 0, (struct sockaddr *) &a.a, a.n) < 0) printf("      sendto: %s\n", why(ERR));
    show(r, 300, "receiver");
    CLOSE(r); CLOSE(s);
}

/* does a raw socket of UDP or TCP see the datagrams and segments of others? */
static void copies(void)
{
    sock_t r, s; addr_t a; unsigned char syn[20]; unsigned short c; unsigned char ps[32];
    printf("  a raw socket of UDP, a datagram to 127.0.0.1 port 33434\n");
    r = rawSock(AF_INET, IPPROTO_UDP, "127.0.0.1");
    if (!BAD(r))
    { address("127.0.0.1", 33434, &a); s = socket(AF_INET, SOCK_DGRAM, 0);
      sendto(s, "hello", 5, 0, (struct sockaddr *) &a.a, a.n); show(r, 300, "raw"); CLOSE(s); CLOSE(r); }
    printf("  a raw socket of TCP, a connection to 127.0.0.1 port 7\n");
    r = rawSock(AF_INET, IPPROTO_TCP, "127.0.0.1");
    if (!BAD(r))
    { tcp7("127.0.0.1", 3000); show(r, 300, "raw");
      address("127.0.0.1", 0, &a);
      memset(syn, 0, 20); syn[0] = 0x9c; syn[1] = 0x40; syn[3] = 9; syn[12] = 0x50; syn[13] = 2; syn[14] = 4;
      memset(ps, 0, 32); ps[0] = 127; ps[3] = 1; ps[4] = 127; ps[7] = 1; ps[9] = 6; ps[11] = 20; memcpy(ps + 12, syn, 20);
      c = sum(ps, 32); syn[16] = c >> 8; syn[17] = c & 255;
      printf("    a SYN of our own to port 9: ");
      if (sendto(r, (char *) syn, 20, 0, (struct sockaddr *) &a.a, a.n) < 0) printf("%s\n", why(ERR));
      else { printf("sent\n"); show(r, 300, "raw"); }
      CLOSE(r); }
}

static void privileged(int n, char **hosts)
{
    int i, on = 1; sock_t s;
    printf("\nAS ADMINISTRATOR\n  sockets\n");
    opens("SOCK_RAW ICMP",      AF_INET,  SOCK_RAW, IPPROTO_ICMP);
    opens("SOCK_RAW ICMPv6",    AF_INET6, SOCK_RAW, IPPROTO_ICMPV6);
    opens("SOCK_RAW IGMP",      AF_INET,  SOCK_RAW, 2);
    opens("SOCK_RAW 0",         AF_INET,  SOCK_RAW, 0);
    opens("SOCK_RAW 255",       AF_INET,  SOCK_RAW, 255);
    opens("SOCK_RAW 256",       AF_INET,  SOCK_RAW, 256);
    opens("SOCK_RAW 0 IPv6",    AF_INET6, SOCK_RAW, 0);
    opens("SOCK_RAW 255 IPv6",  AF_INET6, SOCK_RAW, 255);
    opens("SOCK_RAW ICMP over IPv6", AF_INET6, SOCK_RAW, IPPROTO_ICMP);
    opens("SOCK_DGRAM ICMP",    AF_INET,  SOCK_DGRAM, IPPROTO_ICMP);
    s = socket(AF_INET6, SOCK_RAW, 253);
    if (!BAD(s))
    {
#ifdef IPV6_HDRINCL
        printf("    IPV6_HDRINCL: %s\n", setsockopt(s, IPPROTO_IPV6, IPV6_HDRINCL, (char *) &on, sizeof on) ? why(ERR) : "taken");
#else
        printf("    IPV6_HDRINCL: not in the headers\n");
#endif
        on = 2;
#ifdef IPV6_CHECKSUM
        printf("    IPV6_CHECKSUM: %s\n", setsockopt(s, IPPROTO_IPV6, IPV6_CHECKSUM, (char *) &on, sizeof on) ? why(ERR) : "taken");
#else
        printf("    IPV6_CHECKSUM: not in the headers\n");
#endif
        CLOSE(s);
    }
    printf("  echo\n");
    pingWith(SOCK_RAW, "127.0.0.1", 300); pingWith(SOCK_RAW, "::1", 300);
    for (i = 0; i < n; i++) pingWith(SOCK_RAW, hosts[i], 1000);
    between("127.0.0.1"); between("::1");
    header(0, "127.0.0.1"); header(1, "127.0.0.1"); header(0, "0.0.0.0"); header(0, "192.0.2.7");
    copies();
    fflush(stdout);
}

#ifdef _WIN32
/* the same program with a token without the administrators' group            */
static void withoutRights(void)
{
    HANDLE t, r; SID_AND_ATTRIBUTES d; BYTE sid[SECURITY_MAX_SID_SIZE]; DWORD n = sizeof sid;
    STARTUPINFOA si; PROCESS_INFORMATION pi; char c[2048];
    CreateWellKnownSid(WinBuiltinAdministratorsSid, NULL, sid, &n);
    d.Sid = sid; d.Attributes = 0;
    OpenProcessToken(GetCurrentProcess(), TOKEN_ALL_ACCESS, &t);
    if (!CreateRestrictedToken(t, DISABLE_MAX_PRIVILEGE, 1, &d, 0, NULL, 0, NULL, &r))
    { printf("CreateRestrictedToken: %s\n", why(GetLastError())); return; }
    memset(&si, 0, sizeof si); si.cb = sizeof si;
    strcpy(c, GetCommandLineA()); fflush(stdout);
    if (!CreateProcessAsUserA(r, NULL, c, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi))
    { printf("CreateProcessAsUser: %s\n", why(GetLastError())); return; }
    WaitForSingleObject(pi.hProcess, 120000);
}
static int administrator(void)
{
    BYTE sid[SECURITY_MAX_SID_SIZE]; DWORD n = sizeof sid; BOOL is = FALSE;
    CreateWellKnownSid(WinBuiltinAdministratorsSid, NULL, sid, &n);
    CheckTokenMembership(NULL, sid, &is); return is;
}
#endif

int main(int argc, char **argv)
{
#ifdef _WIN32
    WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
    if (administrator()) { privileged(argc - 1, argv + 1); withoutRights(); }
    else unprivileged(argc - 1, argv + 1);
#else
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (geteuid() == 0)
    {
        pid_t p;
        privileged(argc - 1, argv + 1);
        p = fork();
        if (p == 0)
        {
            setgroups(0, NULL);
            if (setgid(12345) || setuid(12345)) { printf("setuid: %s\n", why(errno)); _exit(1); }
            unprivileged(argc - 1, argv + 1); fflush(stdout); _exit(0);
        }
        waitpid(p, NULL, 0);
    }
    else unprivileged(argc - 1, argv + 1);
#endif
    return 0;
}
