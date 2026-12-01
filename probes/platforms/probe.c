/* What NetBSD, Solaris and OpenIndiana do where ooSockets' tests fail there
 * (platforms.yml), measured with plain sockets, no ooSockets:
 *   A. the largest datagram a socket sends, by SO_SNDBUF, over IPv4, IPv6
 *      and from a socket of IPv6 to an IPv4 address;
 *   B. whether a socket gets the datagrams of a group another socket on its
 *      port joined, and whether the system tells a datagram's destination
 *      (IP_RECVDSTADDR, IP_PKTINFO, IPV6_RECVPKTINFO);
 *   C. multicast on each interface: join, send, does it arrive.
 * cc -o probe probe.c   (Solaris, illumos: -lsocket -lnsl)
 * Results: README.md.                                                      */
#if defined(__linux__)
  #define _GNU_SOURCE
#endif
#if defined(__sun)
  #define _XOPEN_SOURCE 600
  #define __EXTENSIONS__
#endif
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/if.h>
#include <ifaddrs.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char *GROUP4 = "239.255.42.200";
static const char *GROUP6 = "ff12::4297";

static const char *err(void) { static char b[128]; snprintf(b, sizeof b, "errno %d (%s)", errno, strerror(errno)); return b; }

static void salen(struct sockaddr *sa, socklen_t len)
{
#if defined(__APPLE__) || defined(__FreeBSD__) || defined(__NetBSD__) || defined(__OpenBSD__) || defined(__DragonFly__)
    sa->sa_len = (unsigned char)len;
#else
    (void)sa; (void)len;
#endif
}

static socklen_t addr4(struct sockaddr_storage *ss, const char *a, int port)
{
    struct sockaddr_in *s = (struct sockaddr_in *)ss;
    memset(ss, 0, sizeof *ss);
    s->sin_family = AF_INET; s->sin_port = htons((unsigned short)port);
    inet_pton(AF_INET, a, &s->sin_addr);
    salen((struct sockaddr *)s, sizeof *s);
    return sizeof *s;
}

static socklen_t addr6(struct sockaddr_storage *ss, const char *a, int port)
{
    struct sockaddr_in6 *s = (struct sockaddr_in6 *)ss;
    memset(ss, 0, sizeof *ss);
    s->sin6_family = AF_INET6; s->sin6_port = htons((unsigned short)port);
    inet_pton(AF_INET6, a, &s->sin6_addr);
    salen((struct sockaddr *)s, sizeof *s);
    return sizeof *s;
}

static int portOf(int fd)
{
    struct sockaddr_storage ss; socklen_t len = sizeof ss;
    if (getsockname(fd, (struct sockaddr *)&ss, &len) != 0) return -1;
    return ss.ss_family == AF_INET ? ntohs(((struct sockaddr_in *)&ss)->sin_port)
                                   : ntohs(((struct sockaddr_in6 *)&ss)->sin6_port);
}

static void nonblock(int fd) { fcntl(fd, F_SETFL, fcntl(fd, F_GETFL, 0) | O_NONBLOCK); }

static int waitIn(int fd, int ms)
{
    struct pollfd p; p.fd = fd; p.events = POLLIN; p.revents = 0;
    return poll(&p, 1, ms) > 0;
}

/* ---------------------------------------------------------------- A --- */

static char big[70001];
static char rbuf[70001];

/* 0 sent (arrived: the length received, -1 nothing); else errno */
static int trySend(int s, int r, struct sockaddr_storage *to, socklen_t toLen, int n, long *arrived)
{
    *arrived = -1;
    while (recv(r, rbuf, sizeof rbuf, 0) >= 0) { }           /* drain */
    if (sendto(s, big, (size_t)n, 0, (struct sockaddr *)to, toLen) < 0) return errno ? errno : -1;
    if (waitIn(r, 500)) *arrived = (long)recv(r, rbuf, sizeof rbuf, 0);
    return 0;
}

static void sizes(const char *kind)
{
    int v6 = strcmp(kind, "IPv6") == 0, dual = strcmp(kind, "IPv6 socket to IPv4") == 0;
    int bufs[] = {0, 65536, 131072, 262144, 1048576};
    struct sockaddr_storage me, to; socklen_t meLen, toLen;
    unsigned b;
    int r = socket(v6 ? AF_INET6 : AF_INET, SOCK_DGRAM, 0);
    int rcv = 1048576, limit = v6 ? 65527 : 65507;
    printf("\nA. %s\n", kind);
    if (r < 0) { printf("   no receiving socket: %s\n", err()); return; }
    if (setsockopt(r, SOL_SOCKET, SO_RCVBUF, &rcv, sizeof rcv) != 0)
    {
        rcv = 262144;
        setsockopt(r, SOL_SOCKET, SO_RCVBUF, &rcv, sizeof rcv);
    }
    meLen = v6 ? addr6(&me, "::1", 0) : addr4(&me, "127.0.0.1", 0);
    if (bind(r, (struct sockaddr *)&me, meLen) != 0) { printf("   bind: %s\n", err()); close(r); return; }
    nonblock(r);
    if (v6) toLen = addr6(&to, "::1", portOf(r));
    else if (dual) toLen = addr6(&to, "::ffff:127.0.0.1", portOf(r));
    else toLen = addr4(&to, "127.0.0.1", portOf(r));
    for (b = 0; b < sizeof bufs / sizeof bufs[0]; b++)
    {
        int s = socket(v6 || dual ? AF_INET6 : AF_INET, SOCK_DGRAM, 0);
        int got = 0, lo = 1, hi = 70000, e, zero = 0; socklen_t len = sizeof got;
        long arrived;
        char set[96] = "the default";
        if (s < 0) { printf("   no sending socket: %s\n", err()); break; }
        if (dual && setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero) != 0)
            printf("   IPV6_V6ONLY off: %s\n", err());
        if (bufs[b] != 0)
        {
            if (setsockopt(s, SOL_SOCKET, SO_SNDBUF, &bufs[b], sizeof bufs[b]) == 0) snprintf(set, sizeof set, "set to %d", bufs[b]);
            else snprintf(set, sizeof set, "set to %d FAILS, %s", bufs[b], err());
        }
        getsockopt(s, SOL_SOCKET, SO_SNDBUF, &got, &len);
        if (trySend(s, r, &to, toLen, lo, &arrived) != 0)
        {
            printf("   SO_SNDBUF %s (reads %d): not even 1 byte goes, %s\n", set, got, err());
            close(s); continue;
        }
        while (lo < hi)                     /* the largest that is sent */
        {
            int mid = lo + (hi - lo + 1) / 2;
            if (trySend(s, r, &to, toLen, mid, &arrived) == 0) lo = mid; else hi = mid - 1;
        }
        e = trySend(s, r, &to, toLen, lo, &arrived);
        printf("   SO_SNDBUF %s (reads %d): the largest sent %d (arrived: %ld)", set, got, lo, arrived);
        e = trySend(s, r, &to, toLen, lo + 1, &arrived);
        if (e != 0) { errno = e; printf("; %d: %s", lo + 1, err()); }
        printf("\n");
        e = trySend(s, r, &to, toLen, limit, &arrived);
        errno = e;
        printf("      %d bytes: %s%s", limit, e == 0 ? "sent" : err(), "");
        if (e == 0) printf(", arrived: %ld", arrived);
        e = trySend(s, r, &to, toLen, limit + 1, &arrived);
        errno = e;
        printf("; %d bytes: %s", limit + 1, e == 0 ? "sent" : err());
        if (e == 0) printf(", arrived: %ld", arrived);
        printf("\n");
        close(s);
    }
    close(r);
}

/* ---------------------------------------------------------------- B --- */

static void shared(int fd)
{
    int one = 1;
    if (setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one) != 0) printf("   SO_REUSEADDR: %s\n", err());
#ifdef SO_REUSEPORT
    if (setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &one, sizeof one) != 0) printf("   SO_REUSEPORT: %s\n", err());
#endif
}

static void opt(int fd, int level, int name, const char *text)
{
    int one = 1;
    printf("   %s: %s\n", text, setsockopt(fd, level, name, &one, sizeof one) == 0 ? "accepted" : err());
}

static void askDestination(int fd, int v6)
{
#ifdef IP_RECVDSTADDR
    opt(fd, IPPROTO_IP, IP_RECVDSTADDR, v6 ? "IP_RECVDSTADDR on the socket of IPv6" : "IP_RECVDSTADDR");
#else
    if (!v6) printf("   IP_RECVDSTADDR: not defined\n");
#endif
#ifdef IP_PKTINFO
    opt(fd, IPPROTO_IP, IP_PKTINFO, v6 ? "IP_PKTINFO on the socket of IPv6" : "IP_PKTINFO");
#else
    if (!v6) printf("   IP_PKTINFO: not defined\n");
#endif
#ifdef IP_RECVPKTINFO
    opt(fd, IPPROTO_IP, IP_RECVPKTINFO, v6 ? "IP_RECVPKTINFO on the socket of IPv6" : "IP_RECVPKTINFO");
#endif
    if (v6)
    {
#ifdef IPV6_RECVPKTINFO
        opt(fd, IPPROTO_IPV6, IPV6_RECVPKTINFO, "IPV6_RECVPKTINFO");
#else
        printf("   IPV6_RECVPKTINFO: not defined\n");
#endif
    }
}

/* one datagram, if there is one within a second, and what came with it */
static void receive(int fd, const char *who)
{
    char data[256], text[INET6_ADDRSTRLEN];
    union { char b[512]; struct cmsghdr align; } control;
    struct sockaddr_storage from;
    struct iovec iov; struct msghdr msg; struct cmsghdr *c;
    ssize_t n;
    if (fd < 0) return;
    if (!waitIn(fd, 1000)) { printf("   %s: nothing\n", who); return; }
    memset(&msg, 0, sizeof msg);
    iov.iov_base = data; iov.iov_len = sizeof data - 1;
    msg.msg_name = &from; msg.msg_namelen = sizeof from;
    msg.msg_iov = &iov; msg.msg_iovlen = 1;
    msg.msg_control = control.b; msg.msg_controllen = sizeof control.b;
    n = recvmsg(fd, &msg, 0);
    if (n < 0) { printf("   %s: recvmsg: %s\n", who, err()); return; }
    data[n] = '\0';
    printf("   %s: gets \"%s\"", who, data);
    for (c = CMSG_FIRSTHDR(&msg); c != NULL; c = CMSG_NXTHDR(&msg, c))
    {
#ifdef IP_RECVDSTADDR
        if (c->cmsg_level == IPPROTO_IP && c->cmsg_type == IP_RECVDSTADDR)
        {
            printf("; IP_RECVDSTADDR says %s", inet_ntop(AF_INET, CMSG_DATA(c), text, sizeof text));
            continue;
        }
#endif
#ifdef IP_PKTINFO
        if (c->cmsg_level == IPPROTO_IP && c->cmsg_type == IP_PKTINFO)
        {
            struct in_pktinfo pi; memcpy(&pi, CMSG_DATA(c), sizeof pi);
            printf("; IP_PKTINFO says %s", inet_ntop(AF_INET, &pi.ipi_addr, text, sizeof text));
            continue;
        }
#endif
#ifdef IPV6_PKTINFO
        if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_PKTINFO)
        {
            struct in6_pktinfo pi; memcpy(&pi, CMSG_DATA(c), sizeof pi);
            printf("; IPV6_PKTINFO says %s", inet_ntop(AF_INET6, &pi.ipi6_addr, text, sizeof text));
            continue;
        }
#endif
        printf("; (level %d, type %d)", (int)c->cmsg_level, (int)c->cmsg_type);
    }
    printf("\n");
}

static int member(int v6, int port)
{
    struct sockaddr_storage me; socklen_t len;
    int zero = 0;
    int fd = socket(v6 ? AF_INET6 : AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) { printf("   socket: %s\n", err()); return -1; }
    shared(fd);
    if (v6 && setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &zero, sizeof zero) != 0) printf("   IPV6_V6ONLY off: %s\n", err());
    len = v6 ? addr6(&me, "::", port) : addr4(&me, "0.0.0.0", port);
    if (bind(fd, (struct sockaddr *)&me, len) != 0) { printf("   bind to port %d: %s\n", port, err()); close(fd); return -1; }
    return fd;
}

/* joins GROUP4 on the loopback interface, the ways ooSockets tries */
static int join4(int fd, int v6)
{
    struct ip_mreq m;
#ifdef MCAST_JOIN_GROUP
    {
        struct group_req r; struct sockaddr_storage g;
        memset(&r, 0, sizeof r);
        addr4(&g, GROUP4, 0);
        memcpy(&r.gr_group, &g, sizeof g);
        r.gr_interface = if_nametoindex("lo0") ? if_nametoindex("lo0") : if_nametoindex("lo");
        if (setsockopt(fd, IPPROTO_IP, MCAST_JOIN_GROUP, &r, sizeof r) == 0) { printf("   joined with MCAST_JOIN_GROUP\n"); return 1; }
        printf("   MCAST_JOIN_GROUP: %s\n", err());
    }
#else
    printf("   MCAST_JOIN_GROUP: not defined\n");
#endif
    if (v6)
    {
        struct ipv6_mreq m6; char mapped[64];
        memset(&m6, 0, sizeof m6);
        snprintf(mapped, sizeof mapped, "::ffff:%s", GROUP4);
        inet_pton(AF_INET6, mapped, &m6.ipv6mr_multiaddr);
        m6.ipv6mr_interface = if_nametoindex("lo0") ? if_nametoindex("lo0") : if_nametoindex("lo");
#ifndef IPV6_JOIN_GROUP
  #define IPV6_JOIN_GROUP IPV6_ADD_MEMBERSHIP
#endif
        if (setsockopt(fd, IPPROTO_IPV6, IPV6_JOIN_GROUP, &m6, sizeof m6) == 0) { printf("   joined with IPV6_JOIN_GROUP, %s\n", mapped); return 1; }
        printf("   IPV6_JOIN_GROUP, %s: %s\n", mapped, err());
    }
    memset(&m, 0, sizeof m);
    inet_pton(AF_INET, GROUP4, &m.imr_multiaddr);
    inet_pton(AF_INET, "127.0.0.1", &m.imr_interface);
    if (setsockopt(fd, IPPROTO_IP, IP_ADD_MEMBERSHIP, &m, sizeof m) == 0) { printf("   joined with IP_ADD_MEMBERSHIP, interface 127.0.0.1\n"); return 1; }
    printf("   IP_ADD_MEMBERSHIP, interface 127.0.0.1: %s\n", err());
    return 0;
}

static int sender4(const char *iface)
{
    int s = socket(AF_INET, SOCK_DGRAM, 0);
    unsigned char on = 1; struct in_addr a;
    if (s < 0) return -1;
    if (iface != NULL)
    {
        inet_pton(AF_INET, iface, &a);
        if (setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, &a, sizeof a) != 0) printf("   IP_MULTICAST_IF %s: %s\n", iface, err());
    }
    setsockopt(s, IPPROTO_IP, IP_MULTICAST_LOOP, &on, sizeof on);
    return s;
}

static void groups(int v6)
{
    struct sockaddr_storage to; socklen_t toLen;
    int a, b, h = -1, s, port;
    printf("\nB. Two sockets on one port, %s; only \"b\" joins %s\n", v6 ? "of IPv6 that take IPv4" : "of IPv4", GROUP4);
    a = member(v6, 0);
    if (a < 0) return;
    port = portOf(a);
    b = member(v6, port);
    if (b < 0) { close(a); return; }
    printf("  a:\n"); askDestination(a, v6);
    printf("  b:\n"); askDestination(b, v6);
    if (!join4(b, v6) && v6)
    {
        printf("  b's helper, a socket of IPv4 on the port:\n");
        h = member(0, port);
        if (h >= 0) { askDestination(h, 0); join4(h, 0); }
    }
    s = sender4("127.0.0.1");
    toLen = addr4(&to, GROUP4, port);
    printf("  \"to the group\" sent to %s: %s\n", GROUP4,
           sendto(s, "to the group", 12, 0, (struct sockaddr *)&to, toLen) < 0 ? err() : "sent");
    receive(a, "a"); receive(b, "b"); receive(h, "b's helper");
    toLen = addr4(&to, "127.0.0.1", port);
    printf("  \"to the port\" sent to 127.0.0.1: %s\n",
           sendto(s, "to the port", 11, 0, (struct sockaddr *)&to, toLen) < 0 ? err() : "sent");
    receive(a, "a"); receive(b, "b"); receive(h, "b's helper");
    close(a); close(b); close(s); if (h >= 0) close(h);
}

/* ---------------------------------------------------------------- C --- */

static void oneInterface4(const char *name, const char *addr)   /* addr NULL: the system's choice */
{
    struct sockaddr_storage to; socklen_t toLen;
    struct ip_mreq m;
    int r = member(0, 0), s, e;
    if (r < 0) return;
    memset(&m, 0, sizeof m);
    inet_pton(AF_INET, GROUP4, &m.imr_multiaddr);
    if (addr != NULL) inet_pton(AF_INET, addr, &m.imr_interface);
    e = setsockopt(r, IPPROTO_IP, IP_ADD_MEMBERSHIP, &m, sizeof m);
    printf("  %s (%s): join %s\n", name, addr != NULL ? addr : "0.0.0.0", e == 0 ? "accepted" : err());
    if (e == 0)
    {
        s = sender4(addr);
        toLen = addr4(&to, GROUP4, portOf(r));
        printf("   send: %s\n", sendto(s, "hello", 5, 0, (struct sockaddr *)&to, toLen) < 0 ? err() : "sent");
        receive(r, "the member");
        close(s);
    }
    close(r);
}

static void oneInterface6(const char *name, unsigned index)
{
    struct sockaddr_storage me, to; socklen_t len;
    struct ipv6_mreq m;
    unsigned on = 1;
    int r = socket(AF_INET6, SOCK_DGRAM, 0), s, e;
    if (r < 0) { printf("  %s: socket: %s\n", name, err()); return; }
    shared(r);
    len = addr6(&me, "::", 0);
    if (bind(r, (struct sockaddr *)&me, len) != 0) { printf("  %s: bind: %s\n", name, err()); close(r); return; }
    memset(&m, 0, sizeof m);
    inet_pton(AF_INET6, GROUP6, &m.ipv6mr_multiaddr);
    m.ipv6mr_interface = index;
    e = setsockopt(r, IPPROTO_IPV6, IPV6_JOIN_GROUP, &m, sizeof m);
    printf("  %s (index %u): join %s: %s\n", name, index, GROUP6, e == 0 ? "accepted" : err());
    if (e == 0)
    {
        s = socket(AF_INET6, SOCK_DGRAM, 0);
        if (index != 0 && setsockopt(s, IPPROTO_IPV6, IPV6_MULTICAST_IF, &index, sizeof index) != 0) printf("   IPV6_MULTICAST_IF: %s\n", err());
        setsockopt(s, IPPROTO_IPV6, IPV6_MULTICAST_LOOP, &on, sizeof on);
        len = addr6(&to, GROUP6, portOf(r));
        printf("   send: %s\n", sendto(s, "hello", 5, 0, (struct sockaddr *)&to, len) < 0 ? err() : "sent");
        receive(r, "the member");
        close(s);
    }
    close(r);
}

static void interfaces(void)
{
    struct ifaddrs *list = NULL, *i;
    char text[INET6_ADDRSTRLEN];
    printf("\nC. Multicast on each interface (IPv4: %s; IPv6: %s)\n", GROUP4, GROUP6);
    if (getifaddrs(&list) != 0) { printf("  getifaddrs: %s\n", err()); return; }
    for (i = list; i != NULL; i = i->ifa_next)
    {
        if (i->ifa_addr == NULL) continue;
        if (i->ifa_addr->sa_family != AF_INET && i->ifa_addr->sa_family != AF_INET6) continue;
        if (i->ifa_addr->sa_family == AF_INET) inet_ntop(AF_INET, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, text, sizeof text);
        else inet_ntop(AF_INET6, &((struct sockaddr_in6 *)i->ifa_addr)->sin6_addr, text, sizeof text);
        printf("  interface %s, index %u, %s:%s%s%s\n", i->ifa_name, if_nametoindex(i->ifa_name), text,
               i->ifa_flags & IFF_UP ? " UP" : " down", i->ifa_flags & IFF_LOOPBACK ? " LOOPBACK" : "",
               i->ifa_flags & IFF_MULTICAST ? " MULTICAST" : " (no MULTICAST flag)");
    }
    printf(" IPv4:\n");
    oneInterface4("the system's choice", NULL);
    for (i = list; i != NULL; i = i->ifa_next)
    {
        if (i->ifa_addr == NULL || i->ifa_addr->sa_family != AF_INET || !(i->ifa_flags & IFF_UP)) continue;
        inet_ntop(AF_INET, &((struct sockaddr_in *)i->ifa_addr)->sin_addr, text, sizeof text);
        oneInterface4(i->ifa_name, text);
    }
    printf(" IPv6:\n");
    oneInterface6("the system's choice", 0);
    for (i = list; i != NULL; i = i->ifa_next)
    {
        struct ifaddrs *j; int seen = 0;
        if (i->ifa_addr == NULL || i->ifa_addr->sa_family != AF_INET6 || !(i->ifa_flags & IFF_UP)) continue;
        for (j = list; j != i; j = j->ifa_next)
            if (j->ifa_addr != NULL && j->ifa_addr->sa_family == AF_INET6 && strcmp(j->ifa_name, i->ifa_name) == 0) seen = 1;
        if (!seen) oneInterface6(i->ifa_name, if_nametoindex(i->ifa_name));
    }
    freeifaddrs(list);
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    memset(big, 'x', sizeof big);
    sizes("IPv4");
    sizes("IPv6");
    sizes("IPv6 socket to IPv4");
    groups(0);
    groups(1);
    interfaces();
    return 0;
}
