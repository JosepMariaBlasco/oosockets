/* P12 (Rony, 18/12/2026): what each system's packet capture gives, for raw
   sockets of TCP and UDP where the system gives them nothing (BPF on macOS
   and the BSDs; BPF and PF_PACKET on Solaris and illumos); ip_len and ip_off
   with IP_HDRINCL; the IPv6 header by RFC 3542's ancillary data; what the
   system's ping says by its exit code when only an "unreachable" came.
   Plain C, no ooSockets. Run as root. */
#define __APPLE_USE_RFC_3542 1
#define _GNU_SOURCE 1
#if defined(__sun)
#define __EXTENSIONS__ 1
#define _XPG4_2 1
#endif
#include <sys/types.h>
#include <sys/param.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/select.h>
#include <sys/time.h>
#include <sys/uio.h>
#include <sys/wait.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/if.h>
#include <ifaddrs.h>
#include <poll.h>
#include <pwd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <signal.h>
#if defined(__linux__)
#include <netpacket/packet.h>
#include <net/ethernet.h>
#else
#include <net/bpf.h>
#endif
#if defined(__sun)
#include <sys/sockio.h>
#include <netpacket/packet.h>
#include <libdlpi.h>
#endif

typedef unsigned char u8;
typedef struct { int fd; int packet; unsigned dlt; unsigned blen; char name[64]; } Cap;

static const char *err(int r) { return r < 0 ? strerror(errno) : "ok"; }
static void hex(const u8 *p, int n) { int i; for (i = 0; i < n; i++) printf("%02x", p[i]); }

static int openBpf(int say)
{
#if defined(__linux__)
    (void)say; errno = ENOENT; return -1;
#else
    char n[32]; int i, fd = open("/dev/bpf", O_RDWR), e = errno;
    if (say) printf("  open /dev/bpf: %s\n", err(fd));
    if (fd >= 0) return fd;
    for (i = 0; i < 256; i++)
    {
        snprintf(n, sizeof n, "/dev/bpf%d", i);
        fd = open(n, O_RDWR);
        if (fd >= 0) { if (say) printf("  open %s: ok\n", n); return fd; }
        if (errno != EBUSY) { if (say) printf("  open %s: %s\n", n, strerror(errno)); if (errno != ENOENT) e = errno; break; }
    }
    errno = e;
    return -1;
#endif
}

static int capBpf(Cap *c, const char *ifn)
{
#if defined(__linux__)
    (void)c; (void)ifn; return -1;
#else
    struct ifreq r; u_int one = 1, v = 0; int rc;
    memset(c, 0, sizeof *c);
    c->fd = openBpf(1);
    if (c->fd < 0) return -1;
    v = 1 << 19;
    rc = ioctl(c->fd, BIOCSBLEN, &v); printf("  BIOCSBLEN 524288: %s, %u\n", err(rc), v);
    memset(&r, 0, sizeof r); strncpy(r.ifr_name, ifn, sizeof r.ifr_name - 1);
    rc = ioctl(c->fd, BIOCSETIF, &r); printf("  BIOCSETIF %s: %s\n", ifn, err(rc));
    if (rc < 0) { close(c->fd); return -1; }
    rc = ioctl(c->fd, BIOCIMMEDIATE, &one); printf("  BIOCIMMEDIATE: %s\n", err(rc));
#ifdef BIOCGSEESENT
    v = 99; rc = ioctl(c->fd, BIOCGSEESENT, &v); printf("  BIOCGSEESENT: %s, %u\n", err(rc), v);
#endif
#ifdef BIOCGDIRECTION
    v = 99; rc = ioctl(c->fd, BIOCGDIRECTION, &v); printf("  BIOCGDIRECTION: %s, %u\n", err(rc), v);
#endif
#ifdef BIOCGDIRFILT
    v = 99; rc = ioctl(c->fd, BIOCGDIRFILT, &v); printf("  BIOCGDIRFILT: %s, %u\n", err(rc), v);
#endif
    rc = ioctl(c->fd, BIOCGDLT, &c->dlt); printf("  BIOCGDLT: %s, %u\n", err(rc), c->dlt);
    rc = ioctl(c->fd, BIOCGBLEN, &c->blen); printf("  BIOCGBLEN: %s, %u\n", err(rc), c->blen);
    fcntl(c->fd, F_SETFL, O_NONBLOCK);
    snprintf(c->name, sizeof c->name, "%s", ifn);
    return 0;
#endif
}

#if defined(__sun)
static dlpi_handle_t dh;
/* IP observability: /dev/ipnet, what snoop -I reads */
static int capIpnet(Cap *c, const char *ifn)
{
    int rc = dlpi_open(ifn, &dh, DLPI_DEVIPNET | DLPI_RAW);
    memset(c, 0, sizeof *c); printf("  dlpi_open DEVIPNET RAW: %s\n", dlpi_strerror(rc));
    if (rc != DLPI_SUCCESS) return -1;
    rc = dlpi_bind(dh, DLPI_ANY_SAP, 0); printf("  dlpi_bind: %s\n", dlpi_strerror(rc));
    rc = dlpi_promiscon(dh, DL_PROMISC_SAP); printf("  promisc SAP: %s\n", dlpi_strerror(rc));
    rc = dlpi_promiscon(dh, DL_PROMISC_PHYS); printf("  promisc PHYS: %s\n", dlpi_strerror(rc));
    c->fd = dlpi_fd(dh); c->packet = 2; c->dlt = 226; return 0;
}
static int promisc;
static int capPromisc(Cap *c, const char *ifn)
{
    if (capBpf(c, ifn)) return -1;
    printf("  BIOCPROMISC: %s\n", err(ioctl(c->fd, BIOCPROMISC, 0)));
    return 0;
}
#endif

static int capPacket(Cap *c, const char *ifn)
{
#if defined(__linux__) || defined(__sun)
    struct sockaddr_ll a; int rc;
    memset(c, 0, sizeof *c);
    c->fd = socket(PF_PACKET, SOCK_DGRAM, htons(ETH_P_ALL));
    printf("  socket PF_PACKET SOCK_DGRAM ETH_P_ALL: %s\n", err(c->fd));
    if (c->fd < 0) return -1;
    memset(&a, 0, sizeof a); a.sll_family = AF_PACKET; a.sll_protocol = htons(ETH_P_ALL);
    a.sll_ifindex = if_nametoindex(ifn);
    rc = bind(c->fd, (struct sockaddr *)&a, sizeof a);
    printf("  bind %s (index %d): %s\n", ifn, (int)a.sll_ifindex, err(rc));
    if (rc < 0) { close(c->fd); return -1; }
    c->packet = 1; c->blen = 1 << 17; fcntl(c->fd, F_SETFL, O_NONBLOCK);
    snprintf(c->name, sizeof c->name, "%s", ifn);
    return 0;
#else
    (void)c; (void)ifn; return -1;
#endif
}

/* where the IP packet begins, after the link's header; -1 not IP */
static int ipAt(Cap *c, const u8 *p, int n)
{
    if (c->packet == 1) return 0;
    switch (c->dlt)
    {
        case 0: case 108: return 4;                       /* NULL, LOOP */
        case 1: if (n < 14) return -1;                    /* Ethernet */
                if (p[12] == 8 && p[13] == 0) return 14;
                if (p[12] == 0x86 && p[13] == 0xdd) return 14;
                return -1;
        case 12:                                          /* RAW; OpenBSD's LOOP */
#if defined(__OpenBSD__)
                return 4;
#endif
        case 14: case 101: return 0;
        case 226: return 24;                              /* IPNET */
    }
    return -1;
}

static void summary(const u8 *p, int n, int caplen, int wire, const u8 *link, int ll, int how)
{
    char s[64], d[64]; int proto, h;
    if (n < 20) return;
    if (p[0] >> 4 == 4) { inet_ntop(AF_INET, p + 12, s, 64); inet_ntop(AF_INET, p + 16, d, 64); proto = p[9]; h = (p[0] & 15) * 4; }
    else if (p[0] >> 4 == 6 && n >= 40) { inet_ntop(AF_INET6, p + 8, s, 64); inet_ntop(AF_INET6, p + 24, d, 64); proto = p[6]; h = 40; }
    else { printf("    not IP: "); hex(p, 20); printf("\n"); return; }
    if (n >= h + 4 && proto == 6 && ((p[h] << 8 | p[h+1]) == 22 || (p[h+2] << 8 | p[h+3]) == 22)) return;
    printf("    cap %d wire %d link ", caplen, wire); hex(link, ll); if (how >= 0) printf(" pkttype %d", how);
    printf(" | %s > %s proto %d ip ", s, d, proto); hex(p, h > n ? n : h);
    if (n > h) { printf(" data %d: ", n - h); hex(p + h, n - h > 24 ? 24 : n - h); }
    printf("\n");
}

static u8 *buf;
static int drain(Cap *c, int ms, int limit, int (*f)(const u8 *, int))
{
    struct timeval end, now, t; int seen = 0, got = 0;
    gettimeofday(&end, 0); end.tv_usec += ms * 1000; end.tv_sec += end.tv_usec / 1000000; end.tv_usec %= 1000000;
    for (;;)
    {
        fd_set r; int rc, n; long left;
        gettimeofday(&now, 0);
        left = (end.tv_sec - now.tv_sec) * 1000000L + end.tv_usec - now.tv_usec;
        if (left <= 0) break;
        FD_ZERO(&r); FD_SET(c->fd, &r); t.tv_sec = left / 1000000; t.tv_usec = left % 1000000;
        rc = select(c->fd + 1, &r, 0, 0, &t);
        if (rc <= 0) break;
#if defined(__sun)
        if (c->packet == 2)
        {
            size_t l = 1 << 17; int at = 24;
            if (dlpi_recv(dh, 0, 0, buf, &l, 0, 0) != DLPI_SUCCESS) continue;
            seen++; n = (int)l;
            if (f) { if (f(buf + at, n - at)) return 1; }
            else if (++got <= limit) summary(buf + at, n - at, n, n, buf, at, -1);
            continue;
        }
#endif
        if (c->packet)
        {
#if defined(__linux__) || defined(__sun)
            struct sockaddr_ll a; socklen_t l = sizeof a;
            n = recvfrom(c->fd, buf, 1 << 17, 0, (struct sockaddr *)&a, &l);
            if (n <= 0) continue;
            seen++;
            if (f) { if (f(buf, n)) return 1; }
            else if (++got <= limit) summary(buf, n, n, n, (u8 *)"", 0, a.sll_pkttype);
#endif
        }
#if !defined(__linux__)
        else
        {
            u8 *p, *e;
            n = read(c->fd, buf, c->blen);
            if (n <= 0) { if (errno == EAGAIN) continue; printf("    read: %s\n", strerror(errno)); break; }
            for (p = buf, e = buf + n; p < e; )
            {
                struct bpf_hdr *b = (struct bpf_hdr *)p; u8 *q = p + b->bh_hdrlen; int at = ipAt(c, q, b->bh_caplen);
                seen++;
                if (at >= 0)
                {
                    if (f) { if (f(q + at, b->bh_caplen - at)) return 1; }
                    else if (++got <= limit) summary(q + at, b->bh_caplen - at, b->bh_caplen, b->bh_datalen, q, at, -1);
                }
                p += BPF_WORDALIGN(b->bh_hdrlen + b->bh_caplen);
            }
        }
#endif
    }
    if (!f) printf("    (%d packets)\n", seen);
    return 0;
}

static int udpTo(const char *host, int port, int size, const u8 *data)
{
    static u8 z[40000]; struct sockaddr_in a; struct sockaddr_in6 b; int s, rc, six = strchr(host, ':') != 0, v = 60000;
    memset(&a, 0, sizeof a); memset(&b, 0, sizeof b); memset(z, 'z', sizeof z);
    a.sin_family = AF_INET; a.sin_port = htons(port); inet_pton(AF_INET, host, &a.sin_addr);
    b.sin6_family = AF_INET6; b.sin6_port = htons(port); inet_pton(AF_INET6, host, &b.sin6_addr);
    s = socket(six ? AF_INET6 : AF_INET, SOCK_DGRAM, 0);
    setsockopt(s, SOL_SOCKET, SO_SNDBUF, (char *)&v, sizeof v);
    rc = sendto(s, (char *)(data ? data : z), size, 0, six ? (struct sockaddr *)&b : (struct sockaddr *)&a, six ? sizeof b : sizeof a);
    printf("   UDP %d bytes to %s port %d: %s\n", size, host, port, err(rc));
    return s;
}

static char ext[64], extAddr[64];
static void findExt(void)
{
    int s = socket(AF_INET, SOCK_DGRAM, 0); struct sockaddr_in a; socklen_t l = sizeof a; struct ifaddrs *i, *p;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr);
    if (connect(s, (struct sockaddr *)&a, sizeof a) < 0) { printf("no route: %s\n", strerror(errno)); return; }
    getsockname(s, (struct sockaddr *)&a, &l); close(s); inet_ntop(AF_INET, &a.sin_addr, extAddr, 64);
    if (getifaddrs(&i)) return;
    for (p = i; p; p = p->ifa_next)
    {
        if (p->ifa_addr && p->ifa_addr->sa_family == AF_INET)
        {
            printf("interface %s %s flags %lx\n", p->ifa_name, inet_ntoa(((struct sockaddr_in *)p->ifa_addr)->sin_addr), (unsigned long)p->ifa_flags);
            if (((struct sockaddr_in *)p->ifa_addr)->sin_addr.s_addr == a.sin_addr.s_addr) snprintf(ext, sizeof ext, "%s", p->ifa_name);
        }
    }
}

static void tcpLocal(void)
{
    int l = socket(AF_INET, SOCK_STREAM, 0), c = socket(AF_INET, SOCK_STREAM, 0), s; struct sockaddr_in a; socklen_t n = sizeof a;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    bind(l, (struct sockaddr *)&a, sizeof a); listen(l, 1); getsockname(l, (struct sockaddr *)&a, &n);
    printf("   TCP to 127.0.0.1 port %d: %s\n", ntohs(a.sin_port), err(connect(c, (struct sockaddr *)&a, sizeof a)));
    s = accept(l, 0, 0); if (write(c, "abc", 3) < 0) perror("write"); close(c); close(s); close(l);
}

static void traffic(Cap *c, int loop)
{
    static const u8 dns[] = "\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x07" "example\x03" "com\x00\x00\x01\x00";
    struct pollfd p;
    drain(c, 50, 0, 0);
    if (loop)
    {
        int s = udpTo("127.0.0.1", 9999, 10, 0);
        usleep(50000); p.fd = c->fd; p.events = POLLIN; p.revents = 0;
        printf("   poll says %d", poll(&p, 1, 300)); printf(" revents %x\n", p.revents);
        drain(c, 300, 8, 0); close(s);
        close(udpTo("127.0.0.1", 9999, 30000, 0)); drain(c, 300, 24, 0);
        close(udpTo(extAddr, 9999, 10, 0)); drain(c, 300, 8, 0);
        close(udpTo("::1", 9999, 10, 0)); drain(c, 300, 8, 0);
        tcpLocal(); drain(c, 300, 24, 0);
    }
    else
    {
        int s = udpTo("1.1.1.1", 53, sizeof dns, dns); drain(c, 1500, 8, 0); close(s);
        close(udpTo(extAddr, 9999, 10, 0)); drain(c, 300, 8, 0);
        close(udpTo("192.0.2.1", 9999, 4000, 0)); drain(c, 300, 8, 0);
    }
}

/* ip_len and ip_off with IP_HDRINCL: what the send takes, what goes out and
   what a raw socket receives */
static void hdrincl(Cap *c)
{
    int v, s = socket(AF_INET, SOCK_RAW, 253), r = socket(AF_INET, SOCK_RAW, 253), one = 1; struct sockaddr_in a;
    printf("== IP_HDRINCL: ip_len and ip_off\n");
    if (s < 0) { printf("  socket: %s\n", strerror(errno)); return; }
    setsockopt(s, IPPROTO_IP, IP_HDRINCL, (char *)&one, sizeof one); fcntl(r, F_SETFL, O_NONBLOCK);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    for (v = 0; v < 6; v++)
    {
        u8 p[28], q[2000]; unsigned short len = 28, off = v < 4 ? 0x4000 : 0x2000; int n, i;  /* DF; or MF, more fragments */
        int hostLen = v & 1, hostOff = (v >> 1) & 1;
        memset(p, 0, 28); p[0] = 0x45; p[8] = 9; p[9] = 253; p[4] = 0x12; p[5] = 0x30 + v;
        if (!hostLen) len = htons(len);
        if (v >= 4) { hostOff = v == 5; hostLen = -1; len = 28; }
        if (!hostOff) off = htons(off);
        memcpy(p + 2, &len, 2); memcpy(p + 6, &off, 2); memcpy(p + 12, &a.sin_addr, 4); memcpy(p + 16, &a.sin_addr, 4); memcpy(p + 20, "ABCDEFGH", 8);
        if (v >= 4 && sendto(s, (char *)p, 28, 0, (struct sockaddr *)&a, sizeof a) < 0) { len = htons(28); memcpy(p + 2, &len, 2); }
        else if (v >= 4) { printf("  (length in the machine's order taken)\n"); drain(c, 100, 0, 0); while (recv(r, (char *)q, sizeof q, 0) > 0) ; }
        n = sendto(s, (char *)p, 28, 0, (struct sockaddr *)&a, sizeof a);
        printf("  given len %02x%02x off %02x%02x (%s): %s\n", p[2], p[3], p[6], p[7], v < 4 ? "DF" : "MF", err(n));
        printf("   on the interface:\n"); drain(c, 300, 4, 0);
        for (i = 0; i < 4 && (n = recv(r, (char *)q, sizeof q, 0)) > 0; i++) { printf("   raw socket got %d: ", n); hex(q, n > 28 ? 28 : n); printf("\n"); }
    }
    close(s);
    s = socket(AF_INET, SOCK_RAW, 253);       /* the system's own header, with data that has to be cut */
    { static u8 z[30000]; int sb = 60000; setsockopt(s, SOL_SOCKET, SO_SNDBUF, (char *)&sb, sizeof sb);
      printf("  30000 bytes, the system's header: %s\n", err(sendto(s, (char *)z, 30000, 0, (struct sockaddr *)&a, sizeof a))); usleep(200000);
      drain(c, 300, 3, 0);
      { static u8 q[40000]; int n; while ((n = recv(r, (char *)q, sizeof q, 0)) > 0) { printf("   raw socket got %d: ", n); hex(q, 20); printf("\n"); } } }
    close(s); close(r);
}

/* the fields of the IPv6 header that RFC 3542 lets a program say */
static void six(Cap *c)
{
    int v, s = socket(AF_INET6, SOCK_RAW, 253); struct sockaddr_in6 a;
    printf("== IPv6 header by ancillary data (RFC 3542)\n");
    if (s < 0) { printf("  socket: %s\n", strerror(errno)); return; }
    for (v = 0; v < 6; v++)
    {
        static const char *what[] = { "nothing", "hop limit 7", "traffic class 0x28", "source ::1", "source 2001:db8::1 (not ours)", "flow label 0x12345" };
        union { struct cmsghdr h; char b[256]; } u; struct msghdr m; struct iovec io; struct cmsghdr *h; int x, n;
        memset(&a, 0, sizeof a); a.sin6_family = AF_INET6; inet_pton(AF_INET6, "::1", &a.sin6_addr);
        memset(&m, 0, sizeof m); memset(&u, 0, sizeof u); io.iov_base = "ABCDEFGH"; io.iov_len = 8;
        m.msg_name = (void *)&a; m.msg_namelen = sizeof a; m.msg_iov = &io; m.msg_iovlen = 1; m.msg_control = u.b;
        h = &u.h;
        if (v == 1 || v == 2)
        {
            x = v == 1 ? 7 : 0x28; h->cmsg_level = IPPROTO_IPV6; h->cmsg_type = v == 1 ? IPV6_HOPLIMIT : IPV6_TCLASS;
            h->cmsg_len = CMSG_LEN(sizeof x); memcpy(CMSG_DATA(h), &x, sizeof x); m.msg_controllen = CMSG_SPACE(sizeof x);
        }
        else if (v == 3 || v == 4)
        {
            struct in6_pktinfo pi; memset(&pi, 0, sizeof pi); inet_pton(AF_INET6, v == 3 ? "::1" : "2001:db8::1", &pi.ipi6_addr);
            h->cmsg_level = IPPROTO_IPV6; h->cmsg_type = IPV6_PKTINFO; h->cmsg_len = CMSG_LEN(sizeof pi);
            memcpy(CMSG_DATA(h), &pi, sizeof pi); m.msg_controllen = CMSG_SPACE(sizeof pi);
        }
        else m.msg_control = 0;
        if (v == 5)
        {
            a.sin6_flowinfo = htonl(0x12345);
#ifdef IPV6_AUTOFLOWLABEL
            x = 0; printf("  IPV6_AUTOFLOWLABEL off: %s\n", err(setsockopt(s, IPPROTO_IPV6, IPV6_AUTOFLOWLABEL, (char *)&x, sizeof x)));
#endif
#ifdef IPV6_FLOWINFO_SEND
            x = 1; printf("  IPV6_FLOWINFO_SEND on: %s\n", err(setsockopt(s, IPPROTO_IPV6, IPV6_FLOWINFO_SEND, (char *)&x, sizeof x)));
#endif
        }
        n = sendmsg(s, &m, 0); printf("  %s: %s\n", what[v], err(n)); drain(c, 250, 3, 0);
    }
#ifdef IPV6_HDRINCL
    { int x = 1; printf("  IPV6_HDRINCL: %s\n", err(setsockopt(s, IPPROTO_IPV6, IPV6_HDRINCL, (char *)&x, sizeof x))); }
#else
    printf("  no IPV6_HDRINCL\n");
#endif
    close(s);
}

static char target[32]; static u8 echo[64]; static int echoLen;
static int isEcho(const u8 *p, int n)
{
    char d[64]; int h = (p[0] & 15) * 4;
    if (n < h + 8 || p[0] >> 4 != 4 || p[9] != 1 || p[h] != 8) return 0;
    inet_ntop(AF_INET, p + 16, d, 64); if (strcmp(d, target)) return 0;
    echoLen = h + 8; memcpy(echo, p, echoLen); return 1;
}
/* ping a silent address; with code >= 0, answer its echo with an ICMP error */
static void ping(Cap *c, const char *to, int type, int code)
{
    char *a[12]; int i = 0, st; pid_t pid; struct timeval t0, t1;
    snprintf(target, sizeof target, "%s", to); echoLen = 0;
#if defined(__sun)
    a[i++] = "/usr/sbin/ping"; a[i++] = "-n"; a[i++] = target; a[i++] = "3";
#else
    a[i++] = access("/sbin/ping", X_OK) ? (access("/bin/ping", X_OK) ? "/usr/bin/ping" : "/bin/ping") : "/sbin/ping";
    a[i++] = "-n"; a[i++] = "-c"; a[i++] = "1";
#if defined(__linux__)
    a[i++] = "-W"; a[i++] = "3";
#elif defined(__APPLE__) || defined(__FreeBSD__) || defined(__DragonFly__)
    a[i++] = "-t"; a[i++] = "3";
#else
    a[i++] = "-w"; a[i++] = "3";
#endif
    a[i++] = target;
#endif
    a[i] = 0;
    printf("  ping %s, %s\n", to, code < 0 ? "nothing sent back" : "an ICMP error sent back"); fflush(stdout);
    drain(c, 50, 0, isEcho); gettimeofday(&t0, 0); pid = fork();
    if (!pid) { dup2(1, 2); execv(a[0], a); printf("exec %s: %s\n", a[0], strerror(errno)); fflush(stdout); _exit(99); }
    if (code >= 0)
    {
        if (drain(c, 2500, 0, isEcho))
        {
            u8 m[8 + 64]; unsigned sum = 0; int k, s = socket(AF_INET, SOCK_RAW, IPPROTO_ICMP), n = 8 + echoLen; struct sockaddr_in to2;
            memset(m, 0, sizeof m); m[0] = type; m[1] = code; memcpy(m + 8, echo, echoLen);
            for (k = 0; k < n; k += 2) sum += m[k] << 8 | m[k + 1];
            sum = (sum >> 16) + (sum & 0xffff); sum += sum >> 16; sum = ~sum & 0xffff; m[2] = sum >> 8; m[3] = sum;
            memset(&to2, 0, sizeof to2); to2.sin_family = AF_INET; inet_pton(AF_INET, extAddr, &to2.sin_addr);
            k = sendto(s, (char *)m, n, 0, (struct sockaddr *)&to2, sizeof to2); printf("  ICMP type %d code %d to ourselves: %s\n", type, code, err(k)); fflush(stdout); close(s);
        }
        else { printf("  its echo was not seen\n"); fflush(stdout); }
    }
    for (i = 0; i < 80 && waitpid(pid, &st, WNOHANG) == 0; i++) usleep(100000);
    if (i == 80) { kill(pid, SIGKILL); waitpid(pid, &st, 0); }
    gettimeofday(&t1, 0);
    printf("  => %s %d after %ld ms\n", WIFEXITED(st) ? "exit code" : "signal", WIFEXITED(st) ? WEXITSTATUS(st) : WTERMSIG(st),
           (long)((t1.tv_sec - t0.tv_sec) * 1000 + (t1.tv_usec - t0.tv_usec) / 1000));
}

static void pass(int (*f)(Cap *, const char *), const char *how, const char *ifn, int loop)
{
    Cap c;
    printf("== %s on %s\n", how, ifn);
    if (f(&c, ifn)) return;
    traffic(&c, loop);
    if (loop) { hdrincl(&c); six(&c); }
    else if (extAddr[0]) { printf("== ping\n"); ping(&c, "192.0.2.1", 0, -1); ping(&c, "192.0.2.1", 3, 1); ping(&c, "192.0.2.1", 11, 0); ping(&c, "127.0.0.1", 0, -1); }
    close(c.fd);
}

int main(void)
{
    const char *lo = if_nametoindex("lo0") ? "lo0" : "lo"; pid_t pid;
    setvbuf(stdout, 0, _IOLBF, 0); signal(SIGPIPE, SIG_IGN); buf = malloc(1 << 20);
    findExt(); printf("loopback %s, outside %s %s\n", lo, ext, extAddr);
#if !defined(__linux__)
    pass(capBpf, "BPF", lo, 1); pass(capBpf, "BPF", ext, 0);
#endif
#if defined(__linux__) || defined(__sun)
#if defined(__sun)
    pass(capPromisc, "BPF promiscuous", ext, 0);
    pass(capIpnet, "ipnet", lo, 1); pass(capIpnet, "ipnet", ext, 0);
#endif
    pass(capPacket, "PF_PACKET", lo, 1); pass(capPacket, "PF_PACKET", ext, 0);
#endif
    printf("== without rights\n"); fflush(stdout); pid = fork();
    if (!pid)
    {
        struct passwd *p = getpwnam("nobody"); int fd;
        if (!p || setgid(p->pw_gid) || setuid(p->pw_uid)) { printf("  nobody: %s\n", strerror(errno)); _exit(1); }
        fd = openBpf(1); if (fd < 0) printf("  BPF: %s\n", strerror(errno));
#if defined(__linux__) || defined(__sun)
        printf("  PF_PACKET: %s\n", err(socket(PF_PACKET, SOCK_DGRAM, htons(ETH_P_ALL))));
#endif
        _exit(0);
    }
    waitpid(pid, 0, 0);
    return 0;
}
