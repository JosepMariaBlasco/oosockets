/* Whether a socket bound to the loopback address of its family can send to
   each other address of this machine, and an unbound one: what
   everyAddressPairs (tests/peer.cls) takes for granted outside Windows.
   Jenkins, 26/12/2026: EADDRNOTAVAIL on macOS 26 (one of two IPv4 addresses
   of one network), EHOSTUNREACH on NetBSD 11 (a global IPv6 address). */
#include <arpa/inet.h>
#include <errno.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

static const char *try(int af, struct sockaddr *to, socklen_t len, int bound)
{
    static char msg[200];
    struct sockaddr_storage r, f;
    socklen_t rl = len, fl = sizeof f;
    struct timeval tv = {1, 0};
    char b[10], from[80] = "?";
    int rs = socket(af, SOCK_DGRAM, 0), c = socket(af, SOCK_DGRAM, 0);
    memcpy(&r, to, len);
    if (bind(rs, (struct sockaddr *)&r, len)) { snprintf(msg, sizeof msg, "bind: %s", strerror(errno)); goto out; }
    getsockname(rs, (struct sockaddr *)&r, &rl);
    setsockopt(rs, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    if (bound)
    {
        memset(&f, 0, sizeof f);
        f.ss_family = af;
        if (af == AF_INET) ((struct sockaddr_in *)&f)->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        else ((struct sockaddr_in6 *)&f)->sin6_addr = in6addr_loopback;
        if (bind(c, (struct sockaddr *)&f, len)) { snprintf(msg, sizeof msg, "bind loopback: %s", strerror(errno)); goto out; }
    }
    if (sendto(c, "x", 1, 0, (struct sockaddr *)&r, rl) < 0) { snprintf(msg, sizeof msg, "SENDTO: errno %d, %s", errno, strerror(errno)); goto out; }
    if (recvfrom(rs, b, sizeof b, 0, (struct sockaddr *)&f, &fl) < 0) { snprintf(msg, sizeof msg, "sent, NOT RECEIVED"); goto out; }
    inet_ntop(af, af == AF_INET ? (void *)&((struct sockaddr_in *)&f)->sin_addr : (void *)&((struct sockaddr_in6 *)&f)->sin6_addr, from, sizeof from);
    snprintf(msg, sizeof msg, "received, from %s", from);
out:
    close(rs); close(c);
    return msg;
}

int main(void)
{
    struct ifaddrs *l, *i;
    getifaddrs(&l);
    for (i = l; i; i = i->ifa_next)
    {
        int af;
        char a[80];
        if (!i->ifa_addr) continue;
        af = i->ifa_addr->sa_family;
        if (af != AF_INET && af != AF_INET6) continue;
        if (af == AF_INET6 && IN6_IS_ADDR_LINKLOCAL(&((struct sockaddr_in6 *)i->ifa_addr)->sin6_addr)) continue;
        socklen_t len = af == AF_INET ? sizeof(struct sockaddr_in) : sizeof(struct sockaddr_in6);
        inet_ntop(af, af == AF_INET ? (void *)&((struct sockaddr_in *)i->ifa_addr)->sin_addr : (void *)&((struct sockaddr_in6 *)i->ifa_addr)->sin6_addr, a, sizeof a);
        printf("%-8s %-40s loopback: %s\n", i->ifa_name, a, try(af, i->ifa_addr, len, 1));
        printf("%-8s %-40s unbound:  %s\n", i->ifa_name, a, try(af, i->ifa_addr, len, 0));
    }
    return 0;
}
