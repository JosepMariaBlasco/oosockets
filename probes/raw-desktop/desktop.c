/* desktop.c: Microsoft documents limits of raw sockets on Windows' client  */
/* editions (Windows 7 and later, "TCP/IP raw sockets"): no TCP data over a  */
/* raw socket, no UDP datagram with a false source address, no bind of a raw */
/* socket of TCP. The Windows Servers of 17/12/2026 sent a SYN of their own; */
/* this checks each limit, as administrator, on desktop Windows             */
/* (windows-11-arm) and, to compare, Windows Server 2025. P12 (g), Rony's     */
/* answer of 18/12/2026; probes/raw-desktop/README.md.                       */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <stdio.h>
#include <string.h>

static const char *why(int e)
{
    static char text[300], r[340];
    size_t n;
    text[0] = 0;
    FormatMessageA(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, e, 0,
                   text, sizeof text, NULL);
    n = strlen(text);
    while (n > 0 && (text[n - 1] == '\r' || text[n - 1] == '\n' || text[n - 1] == '.')) text[--n] = 0;
    _snprintf(r, sizeof r, "%d %s", e, text);
    return r;
}

/* the Internet checksum */
static unsigned short sum(const unsigned char *p, int n)
{
    unsigned long s = 0;
    for (; n > 1; n -= 2, p += 2) s += (p[0] << 8) | p[1];
    if (n) s += p[0] << 8;
    while (s >> 16) s = (s & 0xffff) + (s >> 16);
    return (unsigned short) ~s;
}

static void loopback(struct sockaddr_in *a, int port)
{
    memset(a, 0, sizeof *a);
    a->sin_family = AF_INET;
    a->sin_port = htons((unsigned short) port);
    inet_pton(AF_INET, "127.0.0.1", &a->sin_addr);
}

/* did a datagram come to the UDP socket u, and from where? */
static void arrived(SOCKET u)
{
    fd_set f;
    struct timeval t = {0, 500000};
    char b[100], a[64];
    struct sockaddr_in from;
    int fl = sizeof from, n;
    FD_ZERO(&f);
    FD_SET(u, &f);
    if (select(0, &f, NULL, NULL, &t) <= 0) { printf("    the UDP socket: nothing came in 0.5 s\n"); return; }
    n = recvfrom(u, b, sizeof b, 0, (struct sockaddr *) &from, &fl);
    if (n < 0) { printf("    the UDP socket: recvfrom: %s\n", why(WSAGetLastError())); return; }
    inet_ntop(AF_INET, &from.sin_addr, a, sizeof a);
    printf("    the UDP socket: %d bytes came from %s port %d\n", n, a, ntohs(from.sin_port));
}

/* a UDP datagram through a raw socket of UDP: the system's IP header */
static void udpPlain(SOCKET u, int port)
{
    SOCKET r = socket(AF_INET, SOCK_RAW, IPPROTO_UDP);
    unsigned char p[13];
    struct sockaddr_in to;
    printf("  raw socket of UDP, without IP_HDRINCL\n");
    if (r == INVALID_SOCKET) { printf("    socket: %s\n", why(WSAGetLastError())); return; }
    memset(p, 0, sizeof p);
    p[0] = 0x30; p[1] = 0x3a;                       /* source port 12346 */
    p[2] = (unsigned char) (port >> 8); p[3] = (unsigned char) port;
    p[5] = 13;                                      /* length; checksum 0: none */
    memcpy(p + 8, "hello", 5);
    loopback(&to, 0);
    if (sendto(r, (char *) p, 13, 0, (struct sockaddr *) &to, sizeof to) < 0)
        printf("    sendto: %s\n", why(WSAGetLastError()));
    else
        printf("    sendto: taken\n");
    arrived(u);
    closesocket(r);
}

/* the same with the program's IP header, from source */
static void udpHeader(SOCKET u, int port, const char *source)
{
    SOCKET r = socket(AF_INET, SOCK_RAW, IPPROTO_UDP);
    int on = 1;
    unsigned char p[33];
    struct sockaddr_in to;
    printf("  raw socket of UDP, IP_HDRINCL, source %s\n", source);
    if (r == INVALID_SOCKET) { printf("    socket: %s\n", why(WSAGetLastError())); return; }
    if (setsockopt(r, IPPROTO_IP, IP_HDRINCL, (char *) &on, sizeof on))
        printf("    IP_HDRINCL: %s\n", why(WSAGetLastError()));
    memset(p, 0, sizeof p);
    p[0] = 0x45; p[3] = 33; p[8] = 64; p[9] = 17;  /* IPv4, 33 bytes, TTL 64, UDP */
    inet_pton(AF_INET, source, p + 12);
    inet_pton(AF_INET, "127.0.0.1", p + 16);
    p[20] = 0x30; p[21] = 0x39;                     /* source port 12345 */
    p[22] = (unsigned char) (port >> 8); p[23] = (unsigned char) port;
    p[25] = 13;
    memcpy(p + 28, "hello", 5);
    loopback(&to, 0);
    if (sendto(r, (char *) p, 33, 0, (struct sockaddr *) &to, sizeof to) < 0)
        printf("    sendto: %s\n", why(WSAGetLastError()));
    else
        printf("    sendto: taken\n");
    arrived(u);
    closesocket(r);
}

/* a raw socket of TCP: bind; a SYN, then a segment with data, to a listening */
/* port; does the listener get a connection from the SYN?                    */
static void tcp(void)
{
    SOCKET l = socket(AF_INET, SOCK_STREAM, 0), r;
    struct sockaddr_in a, b;
    int al = sizeof a, port, data, n;
    unsigned char s[25], ps[12 + 25];
    unsigned short c;
    loopback(&a, 0);
    bind(l, (struct sockaddr *) &a, sizeof a);
    listen(l, 4);
    getsockname(l, (struct sockaddr *) &a, &al);
    port = ntohs(a.sin_port);
    printf("  raw socket of TCP (a listener on 127.0.0.1 port %d)\n", port);
    r = socket(AF_INET, SOCK_RAW, IPPROTO_TCP);
    if (r == INVALID_SOCKET) { printf("    socket: %s\n", why(WSAGetLastError())); closesocket(l); return; }
    b = a;
    b.sin_port = 0;
    printf("    bind to 127.0.0.1: %s\n",
           bind(r, (struct sockaddr *) &b, sizeof b) ? why(WSAGetLastError()) : "done");
    for (data = 0; data < 2; data++)
    {
        n = 20 + (data ? 5 : 0);
        memset(s, 0, sizeof s);
        s[0] = 0x9c; s[1] = 0x41;                   /* source port 40001 */
        s[2] = (unsigned char) (port >> 8); s[3] = (unsigned char) port;
        s[7] = 1;                                   /* sequence 1 */
        s[12] = 0x50;                               /* header 20 bytes */
        s[13] = data ? 0x18 : 0x02;                 /* PSH ACK, or SYN */
        s[14] = 0x40;                               /* window */
        if (data) memcpy(s + 20, "hello", 5);
        memset(ps, 0, sizeof ps);                   /* pseudo-header */
        ps[0] = 127; ps[3] = 1; ps[4] = 127; ps[7] = 1; ps[9] = 6; ps[11] = (unsigned char) n;
        memcpy(ps + 12, s, n);
        c = sum(ps, 12 + n);
        s[16] = (unsigned char) (c >> 8); s[17] = (unsigned char) c;
        printf("    a %s to the listening port: sendto %s\n",
               data ? "segment with 5 bytes of data (PSH ACK)" : "SYN",
               sendto(r, (char *) s, n, 0, (struct sockaddr *) &a, sizeof a) < 0 ? why(WSAGetLastError()) : "taken");
    }
    closesocket(r);
    closesocket(l);
}

int main(void)
{
    WSADATA w;
    SOCKET u;
    struct sockaddr_in a;
    int al = sizeof a, port;
    OSVERSIONINFOEXA v;
    WSAStartup(MAKEWORD(2, 2), &w);
    memset(&v, 0, sizeof v);
    v.dwOSVersionInfoSize = sizeof v;
#pragma warning(suppress: 4996)
    GetVersionExA((OSVERSIONINFOA *) &v);
    printf("product type %d (1 workstation, 2 domain controller, 3 server)\n", v.wProductType);
    u = socket(AF_INET, SOCK_DGRAM, 0);
    loopback(&a, 0);
    bind(u, (struct sockaddr *) &a, sizeof a);
    getsockname(u, (struct sockaddr *) &a, &al);
    port = ntohs(a.sin_port);
    printf("a UDP socket on 127.0.0.1 port %d\n", port);
    udpPlain(u, port);
    udpHeader(u, port, "127.0.0.1");
    udpHeader(u, port, "192.0.2.7");
    udpHeader(u, port, "10.11.12.13");
    tcp();
    closesocket(u);
    WSACleanup();
    return 0;
}
