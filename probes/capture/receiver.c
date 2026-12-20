/* P12 (e), v81: what SIO_RCVALL gives with a receiver on the port, with
   fragments, with several captures at once, and how to tell the machine's own
   packets. As administrator. receiver.exe ipv4 [ipv6]  (the adapter's)
   receiver.exe host ipv4 ipv6, with receiver.exe sender ipv4 ipv6 own6 in a
   container: packets that come from another machine. */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mstcpip.h>
#include <mswsock.h>
#include <iphlpapi.h>
#include <stdio.h>
#include <string.h>
#ifndef SIO_RCVALL
#define SIO_RCVALL _WSAIOW(IOC_VENDOR,1)
#endif
typedef struct sockaddr_storage SS;
typedef unsigned char UC;
static LPFN_WSARECVMSG recvMsg;
static char self[MAX_PATH];
static int quiet = 400;   /* ms without packets that end a drain */
static int mk(SS *a, const char *addr, int port)
{
    memset(a, 0, sizeof *a);
    if (strchr(addr, ':')) { struct sockaddr_in6 *b = (void *)a; b->sin6_family = AF_INET6; b->sin6_port = htons((u_short)port); inet_pton(AF_INET6, addr, &b->sin6_addr); return sizeof *b; }
    else { struct sockaddr_in *b = (void *)a; b->sin_family = AF_INET; b->sin_port = htons((u_short)port); inet_pton(AF_INET, addr, &b->sin_addr); return sizeof *b; }
}
static int portOf(SOCKET s) { SS a; int n = sizeof a; getsockname(s, (void *)&a, &n); return ntohs(((struct sockaddr_in *)&a)->sin_port); }
static void txt(SS *a, char *o) { if (a->ss_family == AF_INET6) inet_ntop(AF_INET6, &((struct sockaddr_in6 *)a)->sin6_addr, o, 64); else inet_ntop(AF_INET, &((struct sockaddr_in *)a)->sin_addr, o, 64); }
/* mode 0: an ordinary raw socket */
static SOCKET cap(const char *addr, int proto, int mode)
{
    SS a; int n = mk(&a, addr, 0), e = 0, big = 4 << 20; DWORD v = mode, got = 0, on = 1;
    SOCKET s = socket(a.ss_family, SOCK_RAW, proto);
    if (s == INVALID_SOCKET) { printf("  capture %s proto %d: socket %d\n", addr, proto, WSAGetLastError()); return s; }
    if (bind(s, (void *)&a, n)) e = WSAGetLastError();
    setsockopt(s, SOL_SOCKET, SO_RCVBUF, (char *)&big, sizeof big);
    if (a.ss_family == AF_INET6) { if (setsockopt(s, IPPROTO_IPV6, IPV6_PKTINFO, (char *)&on, 4)) printf("  IPV6_PKTINFO: %d\n", WSAGetLastError()); if (setsockopt(s, IPPROTO_IPV6, IPV6_HOPLIMIT, (char *)&on, 4)) printf("  IPV6_HOPLIMIT: %d\n", WSAGetLastError()); }
    else if (setsockopt(s, IPPROTO_IP, IP_PKTINFO, (char *)&on, 4)) printf("  IP_PKTINFO: %d\n", WSAGetLastError());
    printf("  capture %s proto %d mode %d: bind %d", addr, proto, mode, e); e = 0;
    if (mode && WSAIoctl(s, SIO_RCVALL, &v, 4, 0, 0, &got, 0, 0)) e = WSAGetLastError();
    printf(", SIO_RCVALL %d\n", e);
    return s;
}
/* what came, only of our ports (a, b), and fragments */
static void drain(const char *label, SOCKET s, int p1, int p2)
{
    static UC b[70000]; char ctl[512], from[64], src[64], dst[64]; int shown = 0, other = 0;
    if (s == INVALID_SOCKET) return;
    printf("  [%s]\n", label);
    for (;;)
    {
        fd_set f; struct timeval t = { quiet / 1000, quiet % 1000 * 1000 }; WSAMSG m; WSABUF w; SS a; DWORD n = 0; WSACMSGHDR *c; int hl = -1, ifi = -1;
        FD_ZERO(&f); FD_SET(s, &f); if (select(0, &f, 0, 0, &t) <= 0) break;
        memset(&m, 0, sizeof m); w.buf = (char *)b; w.len = sizeof b; m.name = (void *)&a; m.namelen = sizeof a; m.lpBuffers = &w; m.dwBufferCount = 1; m.Control.buf = ctl; m.Control.len = sizeof ctl;
        if (recvMsg(s, &m, &n, 0, 0)) { printf("   recvmsg: %d\n", WSAGetLastError()); if (++other > 500) break; continue; }
        txt(&a, from); strcpy(dst, "?");
        for (c = WSA_CMSG_FIRSTHDR(&m); c; c = WSA_CMSG_NXTHDR(&m, c))
        {
            if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_PKTINFO) { struct in6_pktinfo *i = (void *)WSA_CMSG_DATA(c); inet_ntop(AF_INET6, &i->ipi6_addr, dst, 64); ifi = i->ipi6_ifindex; }
            else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_HOPLIMIT) hl = *(int *)WSA_CMSG_DATA(c);
            else if (c->cmsg_level == IPPROTO_IP && c->cmsg_type == IP_PKTINFO) { IN_PKTINFO *i = (void *)WSA_CMSG_DATA(c); ifi = i->ipi_ifindex; }
        }
        if (a.ss_family == AF_INET)
        {
            int ihl = (b[0] & 15) * 4, off = (b[6] << 8 | b[7]), q1 = b[ihl] << 8 | b[ihl + 1], q2 = b[ihl + 2] << 8 | b[ihl + 3], frag = off & 0x3fff;
            if (!((frag || b[9] == 1 || q1 == p1 || q2 == p1 || q1 == p2 || q2 == p2) && (b[9] == 6 || b[9] == 17 || b[9] == 1))) { other++; continue; }
            inet_ntop(AF_INET, b + 12, src, 64); inet_ntop(AF_INET, b + 16, dst, 64);
            if (shown++ < 24) printf("   %s>%s proto %d got %lu ip_len %d id %d MF %d off %d ttl %d ports %d>%d ipsum %02x%02x if %d flags %lx\n", src, dst, b[9], n, b[2] << 8 | b[3], b[4] << 8 | b[5], off >> 13 & 1, (off & 0x1fff) * 8, b[8], (off & 0x1fff) ? 0 : q1, (off & 0x1fff) ? 0 : q2, b[10], b[11], ifi, m.dwFlags);
        }
        else
        {
            int q1 = b[0] << 8 | b[1], q2 = b[2] << 8 | b[3];
            if (n < 1400 && !(q1 == p1 || q2 == p1 || q1 == p2 || q2 == p2) && b[0] != 17 && b[0] != 128 && b[0] != 129) { other++; continue; }
            if (shown++ < 24) { int i; printf("   %s>%s got %lu hop %d if %d ports %d>%d flags %lx:", from, dst, n, hl, ifi, q1, q2, m.dwFlags); for (i = 0; i < 16 && i < (int)n; i++) printf(" %02x", b[i]); printf("\n"); }
        }
    }
    printf("   = %d ours, %d others\n", shown, other);
}
static void got(const char *what, SOCKET r) { static char b[70000]; int n; DWORD t = 500; setsockopt(r, SOL_SOCKET, SO_RCVTIMEO, (char *)&t, 4); while ((n = recv(r, b, sizeof b, 0)) >= 0) printf("  %s got %d\n", what, n); }
static SOCKET udp(const char *addr, int port) { SS a; int n = mk(&a, addr, port); SOCKET u = socket(a.ss_family, SOCK_DGRAM, 0); if (bind(u, (void *)&a, n)) printf("  bind udp %s: %d\n", addr, WSAGetLastError()); return u; }
static void to(SOCKET u, const char *addr, int port, int len) { static char b[66000]; SS a; int n = mk(&a, addr, port); memset(b, 'x', len); n = sendto(u, b, len, 0, (void *)&a, n); printf("  send %d to %s: %d\n", len, addr, n < 0 ? -WSAGetLastError() : n); }
static void tcp(const char *addr, int *lp, int *cp)
{
    SS a; int n = mk(&a, addr, 0); SOCKET l = socket(a.ss_family, SOCK_STREAM, 0), c = socket(a.ss_family, SOCK_STREAM, 0), s; bind(l, (void *)&a, n); listen(l, 1); *lp = portOf(l); n = mk(&a, addr, *lp);
    printf("  TCP to a listener: %d\n", connect(c, (void *)&a, n) ? WSAGetLastError() : 0); *cp = portOf(c); s = accept(l, 0, 0); send(c, "abc", 3, 0); Sleep(100); closesocket(c); closesocket(s); closesocket(l);
}
static unsigned sum(const UC *p, int n, unsigned s) { while (n > 1) { s += p[0] << 8 | p[1]; p += 2; n -= 2; } if (n) s += p[0] << 8; return s; }
static unsigned fold(unsigned s) { while (s >> 16) s = (s & 0xffff) + (s >> 16); return ~s & 0xffff; }
/* a UDP datagram of 2000 bytes of data in two fragments made by hand; order 1: the second first */
static void frags(const char *src, const char *dst, int sp, int dp, int order, int id)
{
    static UC u[2008], p[1600]; SS a, b; int six, n, k, i, e[2]; unsigned s; SOCKET r; DWORD on = 1;
    mk(&b, src, 0); n = mk(&a, dst, 0); six = a.ss_family == AF_INET6; memset(u, 'f', sizeof u);
    u[0] = sp >> 8; u[1] = (UC)sp; u[2] = dp >> 8; u[3] = (UC)dp; u[4] = 2008 >> 8; u[5] = 2008 & 255; u[6] = u[7] = 0;
    s = 17 + 2008; if (six) { s = sum((UC *)&((struct sockaddr_in6 *)&b)->sin6_addr, 16, s); s = sum((UC *)&((struct sockaddr_in6 *)&a)->sin6_addr, 16, s); } else { s = sum((UC *)&((struct sockaddr_in *)&b)->sin_addr, 4, s); s = sum((UC *)&((struct sockaddr_in *)&a)->sin_addr, 4, s); }
    s = fold(sum(u, 2008, s)); u[6] = s >> 8; u[7] = (UC)s;
    r = socket(a.ss_family, SOCK_RAW, IPPROTO_RAW); if (six) k = setsockopt(r, IPPROTO_IPV6, IPV6_HDRINCL, (char *)&on, 4); else k = setsockopt(r, IPPROTO_IP, IP_HDRINCL, (char *)&on, 4); if (k) printf("  HDRINCL: %d\n", WSAGetLastError());
    for (k = 0; k < 2; k++)
    {
        int second = k ^ order, off = second ? 1200 : 0, len = second ? 808 : 1200, h = six ? 48 : 20; memset(p, 0, sizeof p);
        if (six) { p[0] = 0x60; p[4] = (len + 8) >> 8; p[5] = (UC)(len + 8); p[6] = 44; p[7] = 64; memcpy(p + 8, &((struct sockaddr_in6 *)&b)->sin6_addr, 16); memcpy(p + 24, &((struct sockaddr_in6 *)&a)->sin6_addr, 16); p[40] = 17; p[42] = off >> 8; p[43] = (UC)(off | !second); p[46] = id >> 8; p[47] = (UC)id; }
        else { p[0] = 0x45; p[2] = (len + 20) >> 8; p[3] = (UC)(len + 20); p[4] = id >> 8; p[5] = (UC)id; i = off / 8 | (second ? 0 : 0x2000); p[6] = i >> 8; p[7] = (UC)i; p[8] = 64; p[9] = 17; memcpy(p + 12, &((struct sockaddr_in *)&b)->sin_addr, 4); memcpy(p + 16, &((struct sockaddr_in *)&a)->sin_addr, 4); }
        memcpy(p + h, u + off, len); e[k] = sendto(r, (char *)p, h + len, 0, (void *)&a, n); if (e[k] < 0) e[k] = -WSAGetLastError();
    }
    printf("  fragments by hand %s>%s%s: %d %d\n", src, dst, order ? ", second first" : "", e[0], e[1]); closesocket(r);
}
static void child(const char *addr, int proto) /* the same capture in another process, at the same time */
{
    char cmd[600]; STARTUPINFOA si; PROCESS_INFORMATION pi; memset(&si, 0, sizeof si); si.cb = sizeof si; sprintf(cmd, "\"%s\" child %s %d", self, addr, proto); fflush(stdout);
    if (!CreateProcessA(0, cmd, 0, 0, TRUE, 0, 0, 0, &si, &pi)) { printf("  child: %lu\n", GetLastError()); return; }
    WaitForSingleObject(pi.hProcess, 20000);
}
static void family(const char *ext, const char *loop, const char *loop2, const char *out)
{
    int six = strchr(ext, ':') != 0, p0 = 0, i, j, p, q, lp, cp; const char *ad[3]; SOCKET s, s2, r, u, x; ad[0] = loop; ad[1] = ext; ad[2] = 0;
    printf("\n######## %s\n", ext);
    for (i = 0; i < 2; i++) for (j = 0; j < 4; j += (j ? 2 : 1))     /* modes 0, 1, 3 */
    {
        const char *a = ad[i];
        printf("== 1. %s to itself, receivers on the ports, mode %d\n", a, j); r = udp(a, 0); p = portOf(r); s = cap(a, p0, j); u = udp(a, 0); q = portOf(u); to(u, a, p, 10); drain("UDP", s, p, q); got("receiver", r);
        tcp(a, &lp, &cp); drain("TCP", s, lp, cp); closesocket(s);
        if (j) { printf("== 2. %s: datagrams of 5000 and 60000, then fragments by hand\n", a); s = cap(a, p0, j); to(u, a, p, 5000); to(u, a, p, 60000); drain("big", s, p, q); got("receiver", r);
            frags(a, a, q, p, 0, 4660); drain("in order", s, p, q); got("receiver", r); frags(a, a, q, p, 1, 4661); drain("second first", s, p, q); got("receiver", r); closesocket(s); }
        closesocket(r); closesocket(u);
    }
    printf("== 3. protocols other than 0 with SIO_RCVALL, on %s\n", ext);
    r = udp(ext, 0); p = portOf(r); u = udp(ext, 0); q = portOf(u);
    for (i = 0; i < 2; i++) { s = cap(ext, i ? 6 : 17, 1); to(u, ext, p, 10); tcp(ext, &lp, &cp); if (s != INVALID_SOCKET) { drain("UDP and TCP, UDP's ports", s, p, q); } closesocket(s); s = cap(ext, i ? 6 : 17, 1); tcp(ext, &lp, &cp); drain("TCP's ports", s, lp, cp); closesocket(s); }
    printf("== 4. two captures of %s and one of %s in a process, one more in another\n", ext, loop);
    s = cap(ext, p0, 1); s2 = cap(ext, p0, 1); x = cap(loop, p0, 1); child(ext, p0); to(u, ext, p, 10); drain("first", s, p, q); drain("second", s2, p, q); drain("loopback's", x, p, q); got("receiver", r); closesocket(s2);
    to(u, ext, p, 11); drain("first, the second closed", s, p, q); closesocket(s); closesocket(x); closesocket(r); closesocket(u);
    if (loop2) { printf("== 5. to %s, captured on %s\n", loop2, loop); s = cap(loop, p0, 1); r = udp(loop2, 0); u = udp(loop, 0); p = portOf(r); q = portOf(u); to(u, loop2, p, 10); drain("loopback", s, p, q); closesocket(s); s = cap(loop2, p0, 1); to(u, loop2, p, 10); drain("bound to it", s, p, q); closesocket(s); closesocket(r); closesocket(u); }
    printf("== 6. to another machine (%s), and what comes back\n", out); s = cap(ext, p0, 1); u = udp(ext, 0); q = portOf(u);
    if (six) to(u, out, 53, 20);
    else { static const UC dns[] = { 18,52,1,0,0,1,0,0,0,0,0,0, 7,'e','x','a','m','p','l','e',3,'c','o','m',0, 0,1,0,1 }; SS a; int n = mk(&a, out, 53); sendto(u, (const char *)dns, sizeof dns, 0, (void *)&a, n); }
    to(u, out, 9999, 4000); drain("UDP out, and the answer", s, q, 9999); got("the UDP socket", u); closesocket(u); closesocket(s);
    printf("== 7. capture on every address (%s)\n", six ? "::" : "0.0.0.0"); s = cap(six ? "::" : "0.0.0.0", p0, 1); closesocket(s);
}
/* the other machine (a container): UDP of 10 and 4000 bytes to port 5555, TCP to 5556 */
static int sender(const char *d4, const char *d6, const char *own6)
{
    int k; const char *d; SOCKET u, c; SS a; int n;
    MIB_UNICASTIPADDRESS_ROW r; NET_IFINDEX x = 0; SS w; mk(&w, d4, 0); GetBestInterfaceEx((void *)&w, &x);
    InitializeUnicastIpAddressEntry(&r); r.InterfaceIndex = x; mk((SS *)&w, own6, 0); memcpy(&r.Address.Ipv6, &w, sizeof r.Address.Ipv6); r.OnLinkPrefixLength = 64; r.DadState = IpDadStatePreferred;
    printf("  (remote) address %s: %lu\n", own6, CreateUnicastIpAddressEntry(&r)); Sleep(4000);
    for (k = 0; k < 2; k++)
    {
        d = k ? d6 : d4; u = socket(k ? AF_INET6 : AF_INET, SOCK_DGRAM, 0); to(u, d, 5555, 10); Sleep(1000); to(u, d, 5555, 4000); Sleep(200);
        c = socket(k ? AF_INET6 : AF_INET, SOCK_STREAM, 0); n = mk(&a, d, 5556); printf("  (remote) connect %s: %d\n", d, connect(c, (void *)&a, n) ? WSAGetLastError() : 0); closesocket(c);
    }
    return 0;
}
static void host(const char *a4, const char *a6)
{
    SOCKET s[2], o, r[2], l[2]; SS a; int k, n;
    for (k = 0; k < 2; k++) { const char *d = k ? a6 : a4; r[k] = udp(d, 5555); l[k] = socket(k ? AF_INET6 : AF_INET, SOCK_STREAM, 0); n = mk(&a, d, 5556); if (bind(l[k], (void *)&a, n)) printf("  bind tcp: %d\n", WSAGetLastError()); listen(l[k], 5); s[k] = cap(d, 0, 1); }
    o = cap(a4, 1, 0);
    quiet = 45000; drain("IPv4, from the other machine", s[0], 5555, 5556); quiet = 1000; drain("IPv6, from the other machine", s[1], 5555, 5556);
    got("the IPv4 receiver", r[0]); got("the IPv6 receiver", r[1]);
}
int main(int argc, char **argv)
{
    WSADATA w; GUID g = WSAID_WSARECVMSG; DWORD n; SOCKET s; setvbuf(stdout, 0, _IONBF, 0);
    WSAStartup(0x202, &w); GetModuleFileNameA(0, self, sizeof self);
    s = socket(AF_INET, SOCK_DGRAM, 0); if (WSAIoctl(s, SIO_GET_EXTENSION_FUNCTION_POINTER, &g, sizeof g, &recvMsg, sizeof recvMsg, &n, 0, 0)) { printf("WSARecvMsg: %d\n", WSAGetLastError()); return 1; } closesocket(s);
    if (argc > 3 && !strcmp(argv[1], "child"))
    {
        SOCKET r = udp(argv[2], 0), u = udp(argv[2], 0); int p = portOf(r), q = portOf(u); printf("  (the other process)\n"); s = cap(argv[2], atoi(argv[3]), 1); to(u, argv[2], p, 12); drain("the other process", s, p, q); return 0;
    }
    if (argc > 4 && !strcmp(argv[1], "sender")) return sender(argv[2], argv[3], argv[4]);
    if (argc > 3 && !strcmp(argv[1], "host")) { host(argv[2], argv[3]); return 0; }
    if (argc > 1) family(argv[1], "127.0.0.1", "127.0.0.2", "168.63.129.16");
    if (argc > 2) family(argv[2], "::1", 0, "fd00::20");
    return 0;
}
