/* v82, after own.c: what own.c left open.
   - Windows: SIO_RCVALL often gives two copies of what the machine itself sends
     to a group or a broadcast address: what tells them apart? Every copy is
     shown: flags, ancillary data, the first bytes. And the groups that
     GetAdaptersAddresses lists.
   - Solaris, illumos: does ipnet tell the direction (DLIOCIPNETINFO)?
   - macOS and the BSDs: the groups the machine is in, by getifmaddrs where
     there is one, and by a packet to the group with a TTL of 0, which does not go
     out and comes back only to a member (own.c: not on FreeBSD): how long it takes.
   As root or administrator. */
#define __APPLE_USE_RFC_3542 1
#if defined(__sun)
#define __EXTENSIONS__ 1
#endif
#ifdef _WIN32
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mswsock.h>
#include <mstcpip.h>
#include <iphlpapi.h>
#include <stdio.h>
#include <string.h>
static IN_ADDR ext4, bcast4; static IN6_ADDR ext6; static unsigned index4;
static LPFN_WSARECVMSG recvMsg;
static void set(SOCKET s, int l, int o, int v) { if (setsockopt(s, l, o, (char *)&v, sizeof v)) printf("  option %d %d: %d\n", l, o, WSAGetLastError()); }
static SOCKET capture(int fam, const void *addr)
{
    struct sockaddr_in a; struct sockaddr_in6 b; DWORD on = 1, n = 0; u_long nb = 1; GUID g = WSAID_WSARECVMSG; SOCKET s = socket(fam, SOCK_RAW, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; memset(&b, 0, sizeof b); b.sin6_family = AF_INET6;
    if (fam == AF_INET) memcpy(&a.sin_addr, addr, 4); else memcpy(&b.sin6_addr, addr, 16);
    if (fam == AF_INET) { set(s, IPPROTO_IP, IP_PKTINFO, 1); set(s, IPPROTO_IP, IP_RECVTTL, 1); }
    else { set(s, IPPROTO_IPV6, IPV6_PKTINFO, 1); set(s, IPPROTO_IPV6, IPV6_HOPLIMIT, 1); }
    if (bind(s, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b) || WSAIoctl(s, SIO_RCVALL, &on, sizeof on, 0, 0, &n, 0, 0)) printf("  SIO_RCVALL: %d\n", WSAGetLastError());
    WSAIoctl(s, SIO_GET_EXTENSION_FUNCTION_POINTER, &g, sizeof g, &recvMsg, sizeof recvMsg, &n, 0, 0);
    ioctlsocket(s, FIONBIO, &nb);
    return s;
}
static void show(const char *which, SOCKET s, const char *mark)
{
    for (;;)
    {
        static unsigned char b[70000]; char c[512]; WSABUF w; WSAMSG m; DWORD n = 0; struct sockaddr_storage f; WSACMSGHDR *h; int i, hit = 0;
        w.buf = (char *)b; w.len = sizeof b; memset(&m, 0, sizeof m); m.name = (void *)&f; m.namelen = sizeof f; m.lpBuffers = &w; m.dwBufferCount = 1; m.Control.buf = c; m.Control.len = sizeof c;
        if (recvMsg(s, &m, &n, 0, 0)) break;
        for (i = 0; i + (int)strlen(mark) <= (int)n && i < 100; i++) if (!memcmp(b + i, mark, strlen(mark))) hit = 1;
        if (!hit) continue;
        printf("    %s: %lu bytes flags %lx", which, n, m.dwFlags);
        for (h = WSA_CMSG_FIRSTHDR(&m); h; h = WSA_CMSG_NXTHDR(&m, h)) { printf(" [%d %d ", h->cmsg_level, h->cmsg_type); for (i = 0; i < (int)(h->cmsg_len - sizeof *h) && i < 24; i++) printf("%02x", WSA_CMSG_DATA(h)[i]); printf("]"); }
        printf(" | "); for (i = 0; i < (int)n && i < 30; i++) printf("%02x%s", b[i], i == 19 ? " " : ""); printf("\n");
    }
}
static SOCKET c4, l4, c6, l6;
static void one(const char *to, int join, int ttl, int size, int times)
{
    int fam = strchr(to, ':') ? AF_INET6 : AF_INET, i; static int k; char mark[32]; static char d[8000]; struct sockaddr_in a; struct sockaddr_in6 b; SOCKET j = socket(fam, SOCK_DGRAM, 0), s = socket(fam, SOCK_DGRAM, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(5017); inet_pton(AF_INET, to, &a.sin_addr); memset(&b, 0, sizeof b); b.sin6_family = AF_INET6; b.sin6_port = htons(5017); inet_pton(AF_INET6, to, &b.sin6_addr);
    if (join && fam == AF_INET) { struct ip_mreq m; m.imr_multiaddr = a.sin_addr; m.imr_interface = ext4; setsockopt(j, IPPROTO_IP, IP_ADD_MEMBERSHIP, (char *)&m, sizeof m); }
    if (join && fam == AF_INET6) { struct ipv6_mreq m; m.ipv6mr_multiaddr = b.sin6_addr; m.ipv6mr_interface = index4; setsockopt(j, IPPROTO_IPV6, IPV6_JOIN_GROUP, (char *)&m, sizeof m); }
    if (fam == AF_INET) { setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, (char *)&ext4, 4); if (ttl >= 0) set(s, IPPROTO_IP, IP_MULTICAST_TTL, ttl); } else { set(s, IPPROTO_IPV6, IPV6_MULTICAST_IF, index4); if (ttl >= 0) set(s, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, ttl); }
    set(s, SOL_SOCKET, SO_BROADCAST, 1); Sleep(100);
    snprintf(mark, sizeof mark, "OWN2:%04d;", ++k); memset(d, 'z', sizeof d); memcpy(d, mark, strlen(mark));
    printf("  %s%s%s size %d, sent %d times\n", to, join ? " joined" : "", ttl == 0 ? " ttl 0" : "", size, times);
    for (i = 0; i < times; i++) if (sendto(s, d, size, 0, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b) < 0) printf("  sendto: %d\n", WSAGetLastError());
    Sleep(300); show("ext", fam == AF_INET ? c4 : c6, mark); show("lo", fam == AF_INET ? l4 : l6, mark);
    if (join)
    {
        static char x[65536]; ULONG n = sizeof x; IP_ADAPTER_ADDRESSES *p = (void *)x; IP_ADAPTER_MULTICAST_ADDRESS *m; int hit = 0;
        GetAdaptersAddresses(fam, 0, 0, p, &n);
        for (; p; p = p->Next) for (m = p->FirstMulticastAddress; m; m = m->Next)
            if (fam == AF_INET ? !memcmp(&((struct sockaddr_in *)m->Address.lpSockaddr)->sin_addr, &a.sin_addr, 4) : !memcmp(&((struct sockaddr_in6 *)m->Address.lpSockaddr)->sin6_addr, &b.sin6_addr, 16)) { hit++; printf("    GetAdaptersAddresses lists it on %lu (ours %u)\n", p->IfIndex, index4); }
        if (!hit) printf("    GetAdaptersAddresses does not list it\n");
    }
    closesocket(j); closesocket(s);
}
int main(void)
{
    WSADATA w; struct sockaddr_in a; int n = sizeof a, i; SOCKET s; IN6_ADDR one6; IN_ADDR lo4; char t[64];
    static char x[65536]; ULONG z = sizeof x; IP_ADAPTER_ADDRESSES *p = (void *)x; IP_ADAPTER_UNICAST_ADDRESS *u;
    setvbuf(stdout, 0, _IONBF, 0); WSAStartup(0x202, &w); s = socket(AF_INET, SOCK_DGRAM, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr); connect(s, (struct sockaddr *)&a, sizeof a); getsockname(s, (struct sockaddr *)&a, &n); ext4 = a.sin_addr;
    GetAdaptersAddresses(AF_INET, 0, 0, p, &z);
    for (; p; p = p->Next) for (u = p->FirstUnicastAddress; u; u = u->Next) if (((struct sockaddr_in *)u->Address.lpSockaddr)->sin_addr.s_addr == ext4.s_addr) { index4 = p->IfIndex; bcast4.s_addr = ext4.s_addr | ~htonl(0xffffffffu << (32 - u->OnLinkPrefixLength)); }
    inet_pton(AF_INET6, "fd01::1", &ext6); inet_pton(AF_INET6, "::1", &one6); inet_pton(AF_INET, "127.0.0.1", &lo4);
    c4 = capture(AF_INET, &ext4); l4 = capture(AF_INET, &lo4); c6 = capture(AF_INET6, &ext6); l6 = capture(AF_INET6, &one6);
    for (i = 0; i < 2; i++) { one("239.1.2.3", i, -1, 40, 1); one("239.1.2.3", i, -1, 40, 2); one("239.1.2.3", i, 0, 40, 1); one("239.1.2.3", i, -1, 4000, 1); one("ff15::4321", i, -1, 40, 1); one("ff15::4321", i, -1, 40, 2); one("ff15::4321", i, -1, 4000, 1); }
    one("255.255.255.255", 0, -1, 40, 1); inet_ntop(AF_INET, &bcast4, t, 64); one(t, 0, -1, 40, 1); one(t, 0, -1, 40, 2); one(t, 0, -1, 4000, 1);
    return 0;
}
#else
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/if.h>
#include <ifaddrs.h>
#include <poll.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#ifdef __sun
#include <stropts.h>
#include <sys/dlpi.h>
#include <libdlpi.h>
#endif
static struct in_addr ext4; static char name[64]; static unsigned idx;
static void find(void)
{
    struct sockaddr_in a; socklen_t l = sizeof a; struct ifaddrs *f, *p; int s = socket(AF_INET, SOCK_DGRAM, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr); connect(s, (struct sockaddr *)&a, sizeof a); getsockname(s, (struct sockaddr *)&a, &l); close(s); ext4 = a.sin_addr;
    getifaddrs(&f); for (p = f; p; p = p->ifa_next) if (p->ifa_addr && p->ifa_addr->sa_family == AF_INET && ((struct sockaddr_in *)p->ifa_addr)->sin_addr.s_addr == ext4.s_addr) snprintf(name, sizeof name, "%s", p->ifa_name);
    idx = if_nametoindex(name); printf("interface %s index %u\n", name, idx);
}
static int join(int fam, const char *to)
{
    int s = socket(fam, SOCK_DGRAM, 0), rc;
    if (fam == AF_INET) { struct ip_mreq m; inet_pton(AF_INET, to, &m.imr_multiaddr); m.imr_interface = ext4; rc = setsockopt(s, IPPROTO_IP, IP_ADD_MEMBERSHIP, (char *)&m, sizeof m); }
    else { struct ipv6_mreq m; inet_pton(AF_INET6, to, &m.ipv6mr_multiaddr); m.ipv6mr_interface = idx; rc = setsockopt(s, IPPROTO_IPV6, IPV6_JOIN_GROUP, (char *)&m, sizeof m); }
    if (rc) printf("  join: %s\n", strerror(errno));
    return s;
}
static void sendTo(int s, int fam, const char *to, int ttl, const char *d, int n)
{
    struct sockaddr_in a; struct sockaddr_in6 b; unsigned char c = ttl; int v = ttl, rc; unsigned i = idx;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; inet_pton(AF_INET, to, &a.sin_addr); memset(&b, 0, sizeof b); b.sin6_family = AF_INET6; inet_pton(AF_INET6, to, &b.sin6_addr); if ((b.sin6_addr.s6_addr[1] & 15) <= 2) b.sin6_scope_id = idx;
    v = 1; setsockopt(s, SOL_SOCKET, SO_BROADCAST, (char *)&v, sizeof v); v = ttl;
    { int t = 0; socklen_t l = sizeof t; getsockopt(s, SOL_SOCKET, SO_TYPE, (char *)&t, &l); if (t == SOCK_DGRAM) { a.sin_port = htons(5017); b.sin6_port = htons(5017); } }
    if (fam == AF_INET) { setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, (char *)&ext4, 4); setsockopt(s, IPPROTO_IP, IP_MULTICAST_TTL, &c, 1); }
    else { setsockopt(s, IPPROTO_IPV6, IPV6_MULTICAST_IF, (char *)&i, sizeof i); setsockopt(s, IPPROTO_IPV6, IPV6_MULTICAST_HOPS, (char *)&v, sizeof v); }
    rc = sendto(s, d, n, 0, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b); if (rc < 0) printf("  sendto %s: %s\n", to, strerror(errno));
}
#ifdef __sun
static void ipnet(void)
{
    static const char *to[] = { "239.1.2.3", "ff02::4321", "255.255.255.255" }; dlpi_handle_t h; int k, j, v, rc; struct strioctl c; static char d[4000], b[70000];
    rc = dlpi_open(name, &h, DLPI_DEVIPNET | DLPI_RAW); printf("dlpi_open: %s\n", dlpi_strerror(rc)); if (rc != DLPI_SUCCESS) return;
    dlpi_bind(h, DLPI_ANY_SAP, 0); dlpi_promiscon(h, DL_PROMISC_SAP); dlpi_promiscon(h, DL_PROMISC_PHYS);
#ifdef DLIOCIPNETINFO
    v = 1; c.ic_cmd = DLIOCIPNETINFO; c.ic_timout = -1; c.ic_len = sizeof v; c.ic_dp = (char *)&v;
    rc = ioctl(dlpi_fd(h), I_STR, &c); printf("DLIOCIPNETINFO: %s, %d; a header of %d\n", rc < 0 ? strerror(errno) : "ok", rc, (int)sizeof(dl_ipnetinfo_t));
#else
    printf("no DLIOCIPNETINFO\n");
#endif
    for (k = 0; k < 3; k++) for (j = 0; j < 2; j++) for (v = 0; v < 2; v++)
    {
        int fam = k == 1 ? AF_INET6 : AF_INET, m = j && k < 2 ? join(fam, to[k]) : -1, s = socket(fam, SOCK_DGRAM, 0);
        memset(d, 'z', sizeof d); memcpy(d, "OWN2SUN;", 8); printf("  %s %s size %d\n", to[k], m >= 0 ? "joined" : "", v ? 4000 : 40);
        sendTo(s, fam, to[k], 1, d, v ? 4000 : 40); usleep(300000);
        for (;;) { size_t l = sizeof b; int i, hit = 0; if (dlpi_recv(h, 0, 0, b, &l, 0, 0) != DLPI_SUCCESS) break; for (i = 0; i < (int)l - 8 && i < 100; i++) hit = hit || !memcmp(b + i, "OWN2SUN;", 8); for (i = (int)l - 40; i > 0 && i < (int)l; i++) hit = hit || b[i] == 'z'; if (!hit) continue;
            printf("    %d bytes: ", (int)l); for (i = 0; i < 52; i++) printf("%02x%s", (unsigned char)b[i], i == 23 ? " " : ""); printf("\n"); }
        if (m >= 0) close(m); close(s);
    }
    dlpi_close(h);
}
#endif
static void ttl0(int fam, const char *to, int member)
{
    int j = member ? join(fam, to) : -1, r = socket(fam, SOCK_RAW, 253), s = socket(fam, SOCK_RAW, 253), k, hits = 0; long worst = 0; struct pollfd p; char b[2000];
    fcntl(r, F_SETFL, O_NONBLOCK);
    for (k = 0; k < 20; k++)
    {
        struct timeval t0, t1; long us; sendTo(s, fam, to, 0, "TTL0", 4); gettimeofday(&t0, 0); p.fd = r; p.events = POLLIN; p.revents = 0;
        if (poll(&p, 1, 100) > 0) { gettimeofday(&t1, 0); hits++; us = (t1.tv_sec - t0.tv_sec) * 1000000L + t1.tv_usec - t0.tv_usec; if (us > worst) worst = us; while (recv(r, b, sizeof b, 0) > 0) ; }
    }
    printf("  ttl 0 to %s%s: came back %d of 20, at most %ld us\n", to, member ? " joined" : "", hits, worst);
#if defined(__APPLE__) || defined(__FreeBSD__) || defined(__DragonFly__)
    {
        struct ifmaddrs *f, *q; char n[64], i[32]; getifmaddrs(&f);
        for (q = f; q; q = q->ifma_next) if (q->ifma_addr && q->ifma_addr->sa_family == fam)
        {
            struct in6_addr x; if (fam == AF_INET) inet_ntop(fam, &((struct sockaddr_in *)q->ifma_addr)->sin_addr, n, 64); else { x = ((struct sockaddr_in6 *)q->ifma_addr)->sin6_addr; inet_ntop(fam, &x, n, 64); }
            printf("    getifmaddrs: %s on %s\n", n, q->ifma_name && q->ifma_name->sa_family == AF_LINK ? (if_indextoname(*(unsigned short *)((char *)q->ifma_name + 2), i) ? i : "?") : "?");
        }
        freeifmaddrs(f);
    }
#endif
    if (j >= 0) close(j); close(r); close(s);
}
int main(void)
{
    int m; setvbuf(stdout, 0, _IONBF, 0); find();
#ifdef __sun
    ipnet();
#endif
    for (m = 0; m < 2; m++) { ttl0(AF_INET, "239.1.2.3", m); ttl0(AF_INET6, "ff02::4321", m); ttl0(AF_INET6, "ff15::4321", m); }
    return 0;
}
#endif
