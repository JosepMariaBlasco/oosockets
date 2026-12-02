/* What close does with SO_LINGER, system by system (ooSockets' Socket~linger).
   A client on the loopback writes until the system takes no more (its peer
   does not read), so that there is data not acknowledged; then SO_LINGER is
   set to 1 second (2 in the last variants) and the socket closed, in several
   ways; the time close took, and what the peer then reads, are printed.
     cc -Wall -o probe probe.c        (Solaris, illumos: -lsocket -lnsl)   */
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <fcntl.h>
#include <poll.h>
#include <time.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <netinet/in.h>
#include <arpa/inet.h>

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void nonblock(int fd, int on)
{
    int f = fcntl(fd, F_GETFL, 0);
    fcntl(fd, F_SETFL, on ? (f | O_NONBLOCK) : (f & ~O_NONBLOCK));
}

enum { BLOCK = 1, SHUT_BOTH = 2, SHUT_SEND = 4, SEC_OPTION = 8, NO_LINGER = 16, TWO = 32, FIONBIO_OFF = 64, PEER_READS = 128 };

static void run(const char *name, int how)
{
    int l = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in sa; memset(&sa, 0, sizeof sa);
    sa.sin_family = AF_INET; sa.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t len = sizeof sa;
    if (bind(l, (struct sockaddr *)&sa, sizeof sa) != 0 || listen(l, 5) != 0 || getsockname(l, (struct sockaddr *)&sa, &len) != 0)
    { printf("%-46s setup failed: %s\n", name, strerror(errno)); return; }
    int c = socket(AF_INET, SOCK_STREAM, 0);
    if (connect(c, (struct sockaddr *)&sa, sizeof sa) != 0) { printf("%-46s connect failed: %s\n", name, strerror(errno)); return; }
    int p = accept(l, NULL, NULL);
    nonblock(c, 1);
    static char chunk[65536]; memset(chunk, 'x', sizeof chunk);
    long written = 0;
    if (how & PEER_READS)
    {
        written = write(c, chunk, 1000);
    }
    else for (;;)
    {
        ssize_t n = write(c, chunk, sizeof chunk);
        if (n > 0) { written += n; continue; }
        struct pollfd pf = { c, POLLOUT, 0 };
        if (poll(&pf, 1, 300) <= 0) break;
    }
    int seconds = (how & TWO) ? 2 : 1;
    int rc = 0; int e = 0;
    if (!(how & NO_LINGER))
    {
        struct linger li; li.l_onoff = 1; li.l_linger = seconds;
        int option = SO_LINGER;
#ifdef SO_LINGER_SEC
        if (how & SEC_OPTION) option = SO_LINGER_SEC;
#endif
        rc = setsockopt(c, SOL_SOCKET, option, &li, sizeof li); e = errno;
    }
    if (how & BLOCK) nonblock(c, 0);
    if (how & FIONBIO_OFF) { int zero = 0; ioctl(c, FIONBIO, &zero); }
    if (how & SHUT_BOTH) shutdown(c, SHUT_RDWR);
    if (how & SHUT_SEND) shutdown(c, SHUT_WR);
    double t = now();
    int crc = close(c); int ce = errno;
    double took = now() - t;
    /* the peer reads now */
    long got = 0; const char *end = "end of stream"; char eb[100];
    for (;;)
    {
        struct pollfd pf = { p, POLLIN, 0 };
        if (poll(&pf, 1, 3000) <= 0) { end = "nothing more for 3 s"; break; }
        ssize_t n = read(p, chunk, sizeof chunk);
        if (n > 0) { got += n; continue; }
        if (n < 0) { snprintf(eb, sizeof eb, "errno %d (%s)", errno, strerror(errno)); end = eb; }
        break;
    }
    printf("%-46s close %.3f s%s%s | written %ld, the peer got %ld, then %s%s%s\n", name, took,
           crc != 0 ? ", failed: " : "", crc != 0 ? strerror(ce) : "", written, got, end,
           rc != 0 ? " | setsockopt failed: " : "", rc != 0 ? strerror(e) : "");
    fflush(stdout);
    close(p); close(l);
}

int main(void)
{
#ifdef SO_LINGER_SEC
    printf("SO_LINGER_SEC is defined\n");
#endif
    run("no linger, non-blocking, close", NO_LINGER);
    run("linger 1, non-blocking, close", 0);
    run("linger 1, blocking, close", BLOCK);
    run("linger 1, blocking, shutdown(RDWR), close", BLOCK | SHUT_BOTH);
    run("linger 1, blocking, shutdown(WR), close", BLOCK | SHUT_SEND);
    run("linger 1, non-blocking, shutdown(RDWR), close", SHUT_BOTH);
    run("linger 1, blocking+FIONBIO off, close", BLOCK | FIONBIO_OFF);
    run("linger 1, blocking+FIONBIO off, shut(RDWR)", BLOCK | FIONBIO_OFF | SHUT_BOTH);
    run("linger 2, blocking, close", BLOCK | TWO);
    run("linger 2, blocking, shutdown(RDWR), close", BLOCK | SHUT_BOTH | TWO);
#ifdef SO_LINGER_SEC
    run("LINGER_SEC 1, blocking, close", BLOCK | SEC_OPTION);
    run("LINGER_SEC 1, blocking, shutdown(RDWR), close", BLOCK | SHUT_BOTH | SEC_OPTION);
    run("LINGER_SEC 2, blocking, shutdown(RDWR), close", BLOCK | SHUT_BOTH | SEC_OPTION | TWO);
#endif
    run("linger 1, blocking, 1000 bytes, close", BLOCK | PEER_READS);
    run("linger 1, blocking, 1000 bytes, shut(RDWR)", BLOCK | PEER_READS | SHUT_BOTH);
    return 0;
}
