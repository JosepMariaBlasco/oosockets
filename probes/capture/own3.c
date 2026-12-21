/* v82: the copy of the machine's own multicast that comes back, on BPF of an
   Ethernet interface (DragonFly): does it have the link's header? */
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/if.h>
#include <net/bpf.h>
#include <ifaddrs.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
static char name[64]; static struct in_addr me;
static int bpf(int seesent)
{
    struct ifreq r; unsigned one = 1, v = 1 << 17, dlt = 0; int fd = open("/dev/bpf", O_RDWR), i; char n[32];
    for (i = 0; fd < 0 && i < 64; i++) { snprintf(n, sizeof n, "/dev/bpf%d", i); fd = open(n, O_RDWR); }
    ioctl(fd, BIOCSBLEN, &v); memset(&r, 0, sizeof r); strncpy(r.ifr_name, name, sizeof r.ifr_name - 1);
    ioctl(fd, BIOCSETIF, &r); ioctl(fd, BIOCIMMEDIATE, &one); ioctl(fd, BIOCGDLT, &dlt);
#ifdef BIOCSSEESENT
    v = seesent; ioctl(fd, BIOCSSEESENT, &v);
#endif
    printf("bpf on %s, dlt %u, seesent %d\n", name, dlt, seesent); fcntl(fd, F_SETFL, O_NONBLOCK); return fd;
}
static void show(int fd)
{
    static char b[1 << 17]; int k, i; char *p;
    while ((k = read(fd, b, sizeof b)) > 0)
        for (p = b; p < b + k; )
        {
            struct bpf_hdr h; memcpy(&h, p, sizeof h); if (!h.bh_hdrlen) break;
            if (memmem(p + h.bh_hdrlen, h.bh_caplen, "OWN3", 4)) { printf("  caplen %u datalen %u: ", h.bh_caplen, h.bh_datalen); for (i = 0; i < 40 && i < (int)h.bh_caplen; i++) printf("%02x%s", (unsigned char)p[h.bh_hdrlen + i], i == 13 ? " " : ""); printf("\n"); }
            p += BPF_WORDALIGN(h.bh_hdrlen + h.bh_caplen);
        }
}
int main(void)
{
    struct sockaddr_in a; socklen_t l = sizeof a; struct ifaddrs *f, *q; int s = socket(AF_INET, SOCK_DGRAM, 0), in, all, j, k; struct ip_mreq m; static char d[4000];
    setvbuf(stdout, 0, _IONBF, 0);
    memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(53); inet_pton(AF_INET, "1.1.1.1", &a.sin_addr); connect(s, (void *)&a, sizeof a); getsockname(s, (void *)&a, &l); me = a.sin_addr; close(s);
    getifaddrs(&f); for (q = f; q; q = q->ifa_next) if (q->ifa_addr && q->ifa_addr->sa_family == AF_INET && ((struct sockaddr_in *)q->ifa_addr)->sin_addr.s_addr == me.s_addr) snprintf(name, sizeof name, "%s", q->ifa_name);
    in = bpf(0); all = bpf(1);
    for (k = 0; k < 2; k++)
    {
        j = socket(AF_INET, SOCK_DGRAM, 0); inet_pton(AF_INET, "239.255.82.1", &m.imr_multiaddr); m.imr_interface = me; setsockopt(j, IPPROTO_IP, IP_ADD_MEMBERSHIP, &m, sizeof m);
        s = socket(AF_INET, SOCK_DGRAM, 0); setsockopt(s, IPPROTO_IP, IP_MULTICAST_IF, &me, sizeof me);
        memset(&a, 0, sizeof a); a.sin_family = AF_INET; a.sin_port = htons(5017); inet_pton(AF_INET, k ? "192.168.122.255" : "239.255.82.1", &a.sin_addr);
        { int on = 1; setsockopt(s, SOL_SOCKET, SO_BROADCAST, &on, sizeof on); }
        memcpy(d, "OWN3", 4); printf("== to %s: %d\n", k ? "the network's broadcast" : "a group it is in", (int)sendto(s, d, 40, 0, (void *)&a, sizeof a));
        usleep(300000); printf(" coming in:\n"); show(in); printf(" all:\n"); show(all); close(s); close(j);
    }
    return 0;
}
