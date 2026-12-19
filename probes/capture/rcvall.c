/* P12 (g): does SIO_RCVALL give TCP's packets on Windows' client editions,
   where a raw socket of TCP gets none? As administrator. */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <mstcpip.h>
#include <stdio.h>
static SOCKET raw(int fam, const char *addr, int mode)
{
    SOCKET s = socket(fam, SOCK_RAW, fam == AF_INET ? IPPROTO_IP : IPPROTO_IPV6); DWORD v = mode, n = 0, t = 700;
    struct sockaddr_in a; struct sockaddr_in6 b; int rc;
    printf(" socket: %d\n", s == INVALID_SOCKET ? WSAGetLastError() : 0); if (s == INVALID_SOCKET) return s;
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; memset(&b, 0, sizeof b); b.sin6_family = AF_INET6;
    if (fam == AF_INET) inet_pton(fam, addr, &a.sin_addr); else inet_pton(fam, addr, &b.sin6_addr);
    rc = bind(s, fam == AF_INET ? (struct sockaddr *)&a : (struct sockaddr *)&b, fam == AF_INET ? sizeof a : sizeof b);
    printf(" bind %s: %d\n", addr, rc ? WSAGetLastError() : 0);
    rc = WSAIoctl(s, SIO_RCVALL, &v, sizeof v, 0, 0, &n, 0, 0); printf(" SIO_RCVALL %d: %d\n", mode, rc ? WSAGetLastError() : 0);
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (char *)&t, sizeof t);
    return s;
}
static void traffic(int fam, const char *addr)
{
    SOCKET l = socket(fam, SOCK_STREAM, 0), c = socket(fam, SOCK_STREAM, 0), s, u = socket(fam, SOCK_DGRAM, 0); struct sockaddr_storage a; int n = sizeof a, k = fam == AF_INET ? sizeof(struct sockaddr_in) : sizeof(struct sockaddr_in6);
    memset(&a, 0, sizeof a); a.ss_family = fam;
    if (fam == AF_INET) inet_pton(fam, addr, &((struct sockaddr_in *)&a)->sin_addr); else inet_pton(fam, addr, &((struct sockaddr_in6 *)&a)->sin6_addr);
    bind(l, (struct sockaddr *)&a, k); listen(l, 1); getsockname(l, (struct sockaddr *)&a, &n);
    printf(" TCP %s port %d: %d\n", addr, ntohs(((struct sockaddr_in *)&a)->sin_port), connect(c, (struct sockaddr *)&a, n) ? WSAGetLastError() : 0);
    s = accept(l, 0, 0); send(c, "abc", 3, 0); sendto(u, "0123456789", 10, 0, (struct sockaddr *)&a, n); closesocket(c); closesocket(s); closesocket(l); closesocket(u);
}
static void show(SOCKET s)
{
    unsigned char b[2000]; int n, i, k = 0, t = 0, u = 0;
    while ((n = recv(s, (char *)b, sizeof b, 0)) > 0)
    {
        if (b[0] >> 4 == 4 && b[9] == 6) t++; if (b[0] >> 4 == 4 && b[9] == 17) u++;
        if (k++ < 12) { printf("  got %d: ", n); for (i = 0; i < n && i < 44; i++) printf("%02x", b[i]); printf("\n"); }
        if (k > 300) break;
    }
    printf("  %d packets (IPv4: TCP %d, UDP %d), then %d\n", k, t, u, WSAGetLastError()); closesocket(s);
}
int main(void)
{
    WSADATA w; DWORD p = 0; SOCKET s, u; struct sockaddr_in a; int n = sizeof a, m; char ext[64];
    WSAStartup(0x202, &w); GetProductInfo(10, 0, 0, 0, &p); printf("product %lx\n", p);
    u = socket(AF_INET, SOCK_DGRAM, 0); memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr);
    connect(u, (struct sockaddr *)&a, sizeof a); getsockname(u, (struct sockaddr *)&a, &n); inet_ntop(AF_INET, &a.sin_addr, ext, 64);
    for (m = 1; m <= 3; m += 2)           /* RCVALL_ON, RCVALL_IPLEVEL */
    {
        printf("== 127.0.0.1\n"); s = raw(AF_INET, "127.0.0.1", m); if (s != INVALID_SOCKET) { traffic(AF_INET, "127.0.0.1"); show(s); }
        printf("== %s, to itself\n", ext); s = raw(AF_INET, ext, m); if (s != INVALID_SOCKET) { traffic(AF_INET, ext); show(s); }
        printf("== %s, to 1.1.1.1 port 80\n", ext); s = raw(AF_INET, ext, m);
        if (s != INVALID_SOCKET) { SOCKET c = socket(AF_INET, SOCK_STREAM, 0); memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(80); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr);
            printf(" connect: %d\n", connect(c, (struct sockaddr *)&a, sizeof a) ? WSAGetLastError() : 0); closesocket(c); show(s); }
        printf("== ::1\n"); s = raw(AF_INET6, "::1", m); if (s != INVALID_SOCKET) { traffic(AF_INET6, "::1"); show(s); }
    }
    return 0;
}
