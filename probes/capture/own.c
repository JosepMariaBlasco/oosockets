/* v82: what the packet capture shows of the machine's OWN multicast and
   broadcast (src/capture.h drops both; a raw socket of Linux gets its own
   broadcasts, and its own multicast if the machine is in the group).
   Each case sends one UDP datagram and one packet of protocol 253, each with
   its own mark, and counts the mark in:
     - every interface's capture: "all" (both directions) and "in" (only what
       the system says that comes in: BIOCSSEESENT 0, OpenBSD's BIOCSDIRFILT,
       PF_PACKET's type; Solaris and Windows do not tell);
     - rx: the UDP socket that joined (or, joined:no, one that did not);
     - raw: a raw socket of protocol 253, in no group: the system's own rule.
   Plain C, no ooSockets. As root or administrator. */
#define __APPLE_USE_RFC_3542 1
#define _GNU_SOURCE 1
#if defined(__sun)
#define __EXTENSIONS__ 1
#endif
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mstcpip.h>
#include <iphlpapi.h>
#define sleepMs(n) Sleep(n)
#define E WSAGetLastError()
#else
#include <sys/types.h>
#include <sys/param.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/if.h>
#include <ifaddrs.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
typedef int SOCKET;
#define INVALID_SOCKET (-1)
#define closesocket close
#define sleepMs(n) usleep((n) * 1000)
#define E errno
#if defined(__linux__)
#include <netpacket/packet.h>
#include <net/ethernet.h>
#elif defined(__sun)
#include <libdlpi.h>
#else
#include <net/bpf.h>
#endif
#endif
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define PORT 5017
#define ROOM (1 << 17)
typedef struct
{
    char name[80]; unsigned index; int loop, has4, has6;
    struct in_addr a4, bcast; struct in6_addr a6;
    SOCKET all, in;                              /* Windows: IPv4's, IPv6's */
    unsigned lenAll, lenIn;
#ifdef __sun
    dlpi_handle_t h;
#endif
} Itf;
static Itf itf[16];
static int nItf, ext = -1, lo = -1, number;
static char *buf;
static SOCKET raw4, raw6;

static void nonBlocking(SOCKET s)
{
#ifdef _WIN32
    u_long one = 1; ioctlsocket(s, FIONBIO, &one);
#else
    fcntl(s, F_SETFL, O_NONBLOCK);
#endif
}

static int has(const char *p, int n, const char *mark)
{
    int i, k = (int)strlen(mark);
    for (i = 0; i + k <= n; i++) if (p[i] == mark[0] && !memcmp(p + i, mark, k)) return 1;
    return 0;
}

static Itf *find(const char *name)
{
    int i;
    for (i = 0; i < nItf; i++) if (!strcmp(itf[i].name, name)) return &itf[i];
    if (nItf == 16) return 0;
    memset(&itf[nItf], 0, sizeof(Itf));
    snprintf(itf[nItf].name, sizeof itf[nItf].name, "%s", name);
    itf[nItf].all = itf[nItf].in = INVALID_SOCKET;
    return &itf[nItf++];
}

static void interfaces(void)
{
    struct sockaddr_in a; socklen_t l = sizeof a; int i; SOCKET s = socket(AF_INET, SOCK_DGRAM, 0);
#ifdef _WIN32
    static char b[65536]; ULONG n = sizeof b; IP_ADAPTER_ADDRESSES *p = (IP_ADAPTER_ADDRESSES *)b; IP_ADAPTER_UNICAST_ADDRESS *u;
    if (GetAdaptersAddresses(AF_UNSPEC, 0, 0, p, &n)) { printf("GetAdaptersAddresses failed\n"); exit(1); }
    for (; p; p = p->Next)
    {
        Itf *t; char name[80];
        if (p->OperStatus != IfOperStatusUp) continue;
        snprintf(name, sizeof name, "%ls", p->FriendlyName);
        t = find(name); if (!t) continue;
        t->index = p->IfIndex ? p->IfIndex : p->Ipv6IfIndex; t->loop = p->IfType == IF_TYPE_SOFTWARE_LOOPBACK;
        for (u = p->FirstUnicastAddress; u; u = u->Next)
        {
            struct sockaddr *q = u->Address.lpSockaddr;
            if (q->sa_family == AF_INET && !t->has4)
            {
                t->has4 = 1; t->a4 = ((struct sockaddr_in *)q)->sin_addr;
                t->bcast.s_addr = t->a4.s_addr | ~htonl(0xffffffffu << (32 - u->OnLinkPrefixLength));
            }
            else if (q->sa_family == AF_INET6 && !t->has6) { t->has6 = 1; t->a6 = ((struct sockaddr_in6 *)q)->sin6_addr; }
        }
    }
#else
    struct ifaddrs *f, *p; char n[64];
    if (getifaddrs(&f)) { perror("getifaddrs"); exit(1); }
    for (p = f; p; p = p->ifa_next)
    {
        Itf *t;
        if (!p->ifa_addr || !(p->ifa_flags & IFF_UP) || (p->ifa_addr->sa_family != AF_INET && p->ifa_addr->sa_family != AF_INET6)) continue;
        snprintf(n, sizeof n, "%s", p->ifa_name); if (strchr(n, ':')) *strchr(n, ':') = 0;
        t = find(n); if (!t) continue;
        t->index = if_nametoindex(n); t->loop = (p->ifa_flags & IFF_LOOPBACK) != 0;
        if (p->ifa_addr->sa_family == AF_INET && !t->has4)
        {
            t->has4 = 1; t->a4 = ((struct sockaddr_in *)p->ifa_addr)->sin_addr;
            if ((p->ifa_flags & IFF_BROADCAST) && p->ifa_broadaddr) t->bcast = ((struct sockaddr_in *)p->ifa_broadaddr)->sin_addr;
        }
        else if (p->ifa_addr->sa_family == AF_INET6 && !t->has6) { t->has6 = 1; t->a6 = ((struct sockaddr_in6 *)p->ifa_addr)->sin6_addr; }
    }
#endif
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr);
    connect(s, (struct sockaddr *)&a, sizeof a); getsockname(s, (struct sockaddr *)&a, &l); closesocket(s);
    for (i = 0; i < nItf; i++)
    {
        char x[64] = "-", y[64] = "-", z[64] = "-";
        if (itf[i].has4) { inet_ntop(AF_INET, &itf[i].a4, x, 64); inet_ntop(AF_INET, &itf[i].bcast, z, 64); }
        if (itf[i].has6) inet_ntop(AF_INET6, &itf[i].a6, y, 64);
        if (itf[i].loop && lo < 0) lo = i;
        if (itf[i].has4 && itf[i].a4.s_addr == a.sin_addr.s_addr) ext = i;
        printf("interface %s index %u%s: %s broadcast %s, %s\n", itf[i].name, itf[i].index, itf[i].loop ? " loopback" : "", x, z, y);
    }
}

/* ---- the captures -------------------------------------------------------- */
#if defined(_WIN32)
static SOCKET rcvall(int fam, struct sockaddr *a, int len)
{
    DWORD on = 1, n = 0; int big = 1 << 20; SOCKET s = socket(fam, SOCK_RAW, 0);
    setsockopt(s, SOL_SOCKET, SO_RCVBUF, (char *)&big, sizeof big);
    if (bind(s, a, len) || WSAIoctl(s, SIO_RCVALL, &on, sizeof on, 0, 0, &n, 0, 0)) { printf("  SIO_RCVALL: %d\n", E); closesocket(s); return INVALID_SOCKET; }
    nonBlocking(s);
    return s;
}
static void openCaptures(Itf *t)
{
    struct sockaddr_in a; struct sockaddr_in6 b;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_addr = t->a4;
    memset(&b, 0, sizeof b); b.sin6_family = AF_INET6; b.sin6_addr = t->a6;
    if (IN6_IS_ADDR_LINKLOCAL(&t->a6)) b.sin6_scope_id = t->index;
    if (t->has4) t->all = rcvall(AF_INET, (struct sockaddr *)&a, sizeof a);
    if (t->has6) t->in = rcvall(AF_INET6, (struct sockaddr *)&b, sizeof b);
}
#elif defined(__sun)
static void openCaptures(Itf *t)
{
    int rc = dlpi_open(t->name, &t->h, DLPI_DEVIPNET | DLPI_RAW);
    if (rc == DLPI_SUCCESS) rc = dlpi_bind(t->h, DLPI_ANY_SAP, 0);
    if (rc == DLPI_SUCCESS) rc = dlpi_promiscon(t->h, DL_PROMISC_SAP);
    if (rc == DLPI_SUCCESS) rc = dlpi_promiscon(t->h, DL_PROMISC_PHYS);
    if (rc != DLPI_SUCCESS) printf("  ipnet %s: %s\n", t->name, dlpi_strerror(rc)); else t->all = dlpi_fd(t->h);
}
#elif defined(__linux__)
static void openCaptures(Itf *t)
{
    struct sockaddr_ll a;
    memset(&a, 0, sizeof a); a.sll_family = AF_PACKET; a.sll_protocol = htons(ETH_P_ALL); a.sll_ifindex = t->index;
    t->all = socket(PF_PACKET, SOCK_DGRAM, htons(ETH_P_ALL));
    if (bind(t->all, (struct sockaddr *)&a, sizeof a)) printf("  PF_PACKET: %s\n", strerror(E));
    nonBlocking(t->all);
}
#else
static SOCKET bpf(Itf *t, int in, unsigned *len)
{
    char n[32]; int i, fd = open("/dev/bpf", O_RDWR); struct ifreq r; unsigned one = 1, v = ROOM;
    for (i = 0; fd < 0 && i < 256; i++)
    {
        snprintf(n, sizeof n, "/dev/bpf%d", i); fd = open(n, O_RDWR);
        if (fd < 0 && errno != EBUSY) break;
    }
    if (fd < 0) { printf("  bpf: %s\n", strerror(errno)); return -1; }
    ioctl(fd, BIOCSBLEN, &v);
    memset(&r, 0, sizeof r); strncpy(r.ifr_name, t->name, sizeof r.ifr_name - 1);
    if (ioctl(fd, BIOCSETIF, &r) < 0) { printf("  BIOCSETIF %s: %s\n", t->name, strerror(errno)); close(fd); return -1; }
    ioctl(fd, BIOCIMMEDIATE, &one); ioctl(fd, BIOCGBLEN, len); nonBlocking(fd);
    if (in)
    {
#if defined(BIOCSSEESENT)
        v = 0; i = ioctl(fd, BIOCSSEESENT, &v);
#elif defined(BIOCSDIRFILT)
        v = BPF_DIRECTION_OUT; i = ioctl(fd, BIOCSDIRFILT, &v);
#else
        i = -1; errno = EINVAL;
#endif
        if (i < 0) printf("  only what comes in, %s: %s\n", t->name, strerror(errno));
    }
    return fd;
}
static void openCaptures(Itf *t) { t->all = bpf(t, 0, &t->lenAll); t->in = bpf(t, 1, &t->lenIn); }
#endif

static void seen(const char *p, int len, const char *u, const char *r, int *n, int at, int *longest)
{
    if (has(p, len, u)) { n[at]++; if (len > *longest) *longest = len; }
    if (has(p, len, r)) n[at + 2]++;
}

/* n: UDP all, UDP in, 253 all, 253 in; -1: not told. */
static void count(Itf *t, const char *u, const char *r, int *n, int *longest)
{
    int k;
    n[0] = n[2] = 0; n[1] = n[3] = -1;
#if defined(_WIN32)
    if (t->all != INVALID_SOCKET) while ((k = recv(t->all, buf, ROOM, 0)) > 0) seen(buf, k, u, r, n, 0, longest);
    if (t->in != INVALID_SOCKET) while ((k = recv(t->in, buf, ROOM, 0)) > 0) seen(buf, k, u, r, n, 0, longest);
#elif defined(__sun)
    while (t->all >= 0)
    {
        size_t l = ROOM;
        if (dlpi_recv(t->h, 0, 0, buf, &l, 0, 0) != DLPI_SUCCESS) break;
        k = (int)l; seen(buf, k, u, r, n, 0, longest);
    }
#elif defined(__linux__)
    n[1] = n[3] = 0;
    for (;;)
    {
        struct sockaddr_ll a; socklen_t l = sizeof a;
        k = recvfrom(t->all, buf, ROOM, 0, (struct sockaddr *)&a, &l); if (k <= 0) break;
        seen(buf, k, u, r, n, 0, longest);
        if (a.sll_pkttype != PACKET_OUTGOING) seen(buf, k, u, r, n, 1, longest);
    }
#else
    int way;
    n[1] = n[3] = 0;
    for (way = 0; way < 2; way++)
    {
        int fd = way ? t->in : t->all, len = way ? t->lenIn : t->lenAll; char *p;
        if (fd < 0) { n[way] = n[way + 2] = -1; continue; }
        while ((k = read(fd, buf, len)) > 0)
            for (p = buf; p < buf + k; )
            {
                struct bpf_hdr h; memcpy(&h, p, sizeof h); if (!h.bh_hdrlen) break;
                seen(p + h.bh_hdrlen, (int)h.bh_caplen, u, r, n, way, longest);
                p += BPF_WORDALIGN(h.bh_hdrlen + h.bh_caplen);
            }
    }
#endif
}

static int got(SOCKET s, const char *mark)
{
    int k, n = 0;
    if (s == INVALID_SOCKET) return -1;
    while ((k = recv(s, buf, ROOM, 0)) > 0) n += has(buf, k, mark);
    return n;
}

/* ---- one case ------------------------------------------------------------ */
static int set(SOCKET s, int level, int name, int value, int byte)
{
    unsigned char c = (unsigned char)value;
#ifdef _WIN32
    byte = 0;
#endif
    return setsockopt(s, level, name, byte ? (char *)&c : (char *)&value, byte ? 1 : sizeof value);
}

static int sendOne(int fam, int type, int proto, const char *to, int via, int loop, int ttl, const char *mark, int size)
{
    SOCKET s = socket(fam, type, proto); int rc, e; static char d[70000];
    struct sockaddr_in a; struct sockaddr_in6 b;
    if (s == INVALID_SOCKET) return E;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(type == SOCK_RAW ? 0 : PORT);
    memset(&b, 0, sizeof b); b.sin6_family = AF_INET6; b.sin6_port = htons(type == SOCK_RAW ? 0 : PORT);
    set(s, SOL_SOCKET, SO_BROADCAST, 1, 0); set(s, SOL_SOCKET, SO_SNDBUF, 60000, 0);
    if (fam == AF_INET)
    {
        inet_pton(AF_INET, to, &a.sin_addr);
        set(s, IPPROTO_IP, IP_MULTICAST_LOOP, loop, 1);
        if (ttl >= 0) set(s, IPPROTO_IP, IP_MULTICAST_TTL, ttl, 1);
        setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, (char *)&itf[via].a4, sizeof itf[via].a4);
    }
    else
    {
        inet_pton(AF_INET6, to, &b.sin6_addr);
        if ((b.sin6_addr.s6_addr[1] & 15) <= 2) b.sin6_scope_id = itf[via].index;
        set(s, IPPROTO_IPV6, IPV6_MULTICAST_LOOP, loop, 0);
        if (ttl >= 0) set(s, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, ttl, 0);
        set(s, IPPROTO_IPV6, IPV6_MULTICAST_IF, (int)itf[via].index, 0);
    }
    memset(d, 'z', sizeof d); memcpy(d, mark, strlen(mark));
    rc = sendto(s, d, size, 0, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b);
    e = rc < 0 ? E : 0;
    closesocket(s);
    return e;
}

/* member: -1 none, else the interface joined on */
static void one(const char *to, int member, int via, int loop, int ttl, int size, int rxLoop)
{
    int fam = strchr(to, ':') ? AF_INET6 : AF_INET, i, eu, er, ej = 0, longest = 0, rxGot, rawGot;
    char u[32], r[32]; SOCKET rx; struct sockaddr_in a; struct sockaddr_in6 b;
    if (fam == AF_INET ? !itf[via].has4 : !itf[via].has6) return;
    if (member >= 0 && fam == AF_INET6 && !itf[member].has6) return;
    rx = socket(fam, SOCK_DGRAM, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(PORT);
    memset(&b, 0, sizeof b); b.sin6_family = AF_INET6; b.sin6_port = htons(PORT);
    set(rx, SOL_SOCKET, SO_REUSEADDR, 1, 0);
    if (bind(rx, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b)) printf("bind: %d\n", E);
    nonBlocking(rx);
    if (!rxLoop) set(rx, fam == AF_INET ? IPPROTO_IP : IPPROTO_IPV6, fam == AF_INET ? IP_MULTICAST_LOOP : IPV6_MULTICAST_LOOP, 0, fam == AF_INET);
    if (member >= 0 && fam == AF_INET)
    {
        struct ip_mreq m; inet_pton(AF_INET, to, &m.imr_multiaddr); m.imr_interface = itf[member].a4;
        ej = setsockopt(rx, IPPROTO_IP, IP_ADD_MEMBERSHIP, (char *)&m, sizeof m) ? E : 0;
    }
    else if (member >= 0)
    {
        struct ipv6_mreq m; inet_pton(AF_INET6, to, &m.ipv6mr_multiaddr); m.ipv6mr_interface = itf[member].index;
        ej = setsockopt(rx, IPPROTO_IPV6, IPV6_JOIN_GROUP, (char *)&m, sizeof m) ? E : 0;
    }
    sleepMs(60);
    number++; snprintf(u, sizeof u, "OWN:U:%04d;", number); snprintf(r, sizeof r, "OWN:R:%04d;", number);
    eu = sendOne(fam, SOCK_DGRAM, 0, to, via, loop, ttl, u, size);
    er = sendOne(fam, SOCK_RAW, 253, to, via, loop, ttl, r, size);
    sleepMs(250);
    printf("%3d %-15s joined:%-3s via:%-3s loop:%d", number, to, member < 0 ? "no" : member == lo ? "lo" : "ext", via == lo ? "lo" : "ext", loop);
    if (!rxLoop) printf(" rxloop:0");
    if (ttl >= 0) printf(" ttl:%d", ttl);
    if (size > 100) printf(" size:%d", size);
    if (ej) printf(" JOIN ERROR %d", ej);
    if (eu || er) printf(" SEND ERROR udp %d, 253 %d", eu, er);
    for (i = 0; i < nItf; i++)
    {
        int n[4]; count(&itf[i], u, r, n, &longest);
        if (i != ext && i != lo && n[0] + n[2] == 0) continue;
        printf(" | %s udp %d", i == lo ? "lo" : i == ext ? "ext" : itf[i].name, n[0]); if (n[1] >= 0) printf(" (in %d)", n[1]);
        printf(" 253 %d", n[2]); if (n[3] >= 0) printf(" (in %d)", n[3]);
    }
    rxGot = got(rx, u); rawGot = got(fam == AF_INET ? raw4 : raw6, r);
    printf(" | rx %d raw %d | longest %d\n", rxGot, rawGot, longest);
#ifndef _WIN32
    if (member == ext && loop && ttl < 0 && size < 100 && rxLoop)
    {
        char c[200]; snprintf(c, sizeof c, "(ifmcstat; netstat -gn) 2>/dev/null | grep -i '%s' | sed 's/^/      listed: /'", to);
        fflush(stdout); if (system(c)) { }
    }
#endif
    closesocket(rx);
}

int main(void)
{
    static const char *groups[] = { "239.1.2.3", "ff02::4321", "ff15::4321" }; int g, m, loop, via, i; char d[64];
#ifdef _WIN32
    WSADATA w; WSAStartup(0x202, &w);
#endif
    setvbuf(stdout, 0, _IONBF, 0); buf = malloc(ROOM * 2); interfaces();
    if (ext < 0 || lo < 0) { printf("no interface\n"); return 1; }
    for (i = 0; i < nItf; i++) openCaptures(&itf[i]);
    raw4 = socket(AF_INET, SOCK_RAW, 253); raw6 = socket(AF_INET6, SOCK_RAW, 253);
#ifdef _WIN32
    { struct sockaddr_in a; memset(&a, 0, sizeof a); a.sin_family = AF_INET; bind(raw4, (struct sockaddr *)&a, sizeof a); }
    { struct sockaddr_in6 a; memset(&a, 0, sizeof a); a.sin6_family = AF_INET6; bind(raw6, (struct sockaddr *)&a, sizeof a); }
#endif
    if (raw4 != INVALID_SOCKET) nonBlocking(raw4);
    if (raw6 != INVALID_SOCKET) nonBlocking(raw6);
    for (g = 0; g < 3; g++)
    {
        printf("== %s\n", groups[g]);
        for (m = 0; m < 3; m++) for (via = 0; via < 2; via++) for (loop = 1; loop >= 0; loop--)
            one(groups[g], m == 0 ? -1 : m == 1 ? ext : lo, via ? lo : ext, loop, -1, 40, 1);
        one(groups[g], ext, ext, 1, -1, 40, 0);
        printf("-- not on the wire\n");
        one(groups[g], -1, ext, 1, 0, 40, 1); one(groups[g], ext, ext, 1, 0, 40, 1);
        printf("-- in fragments\n");
        one(groups[g], -1, ext, 1, -1, 4000, 1); one(groups[g], ext, ext, 1, -1, 4000, 1);
    }
    printf("== everybody's group\n");
    one("224.0.0.1", -1, ext, 1, -1, 40, 1); one("224.0.0.1", -1, lo, 1, -1, 40, 1);
    one("ff02::1", -1, ext, 1, -1, 40, 1); one("ff02::1", -1, lo, 1, -1, 40, 1);
    printf("== broadcast\n"); inet_ntop(AF_INET, &itf[ext].bcast, d, 64);
    one("255.255.255.255", -1, ext, 1, -1, 40, 1); one(d, -1, ext, 1, -1, 40, 1);
    one(d, -1, ext, 1, -1, 1400, 1); one(d, -1, ext, 1, -1, 4000, 1);
    return 0;
}
