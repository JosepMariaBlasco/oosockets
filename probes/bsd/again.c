/* A connection given up and made again from the same local port, to an
   address that does not answer: what the second one gets (ooSockets' second
   round, connectStep). cc again.c && ./a.out [address] */
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static double now(void) { struct timeval t; gettimeofday(&t, NULL); return t.tv_sec + t.tv_usec / 1e6; }

static void one(const char *host, int local, int ms)
{
    struct sockaddr_in a;
    memset(&a, 0, sizeof(a));
    a.sin_family = AF_INET;
    int s = socket(AF_INET, SOCK_STREAM, 0), on = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &on, sizeof(on));
    if (local)
    {
        a.sin_port = htons(local);
        if (bind(s, (struct sockaddr *)&a, sizeof(a))) { printf("  bind: %s\n", strerror(errno)); close(s); return; }
    }
    fcntl(s, F_SETFL, O_NONBLOCK);
    a.sin_port = htons(9);
    inet_pton(AF_INET, host, &a.sin_addr);
    double t = now();
    int rc = connect(s, (struct sockaddr *)&a, sizeof(a));
    if (rc && errno != EINPROGRESS) { printf("  connect: %s at once\n", strerror(errno)); close(s); return; }
    struct pollfd p = {s, POLLOUT, 0};
    int n = poll(&p, 1, ms), e = 0;
    socklen_t len = sizeof(e);
    getsockopt(s, SOL_SOCKET, SO_ERROR, &e, &len);
    printf("  local port %d: after %.3f s poll %d revents %x: %s\n", local, now() - t, n, p.revents, n ? strerror(e) : "no answer");
    close(s);
}

int main(int argc, char **argv)
{
    const char *host = argc > 1 ? argv[1] : "192.0.2.1";
    printf("to %s, one after another:\n", host);
    one(host, 0, 2000); one(host, 23456, 250); one(host, 23456, 2000); one(host, 23456, 2000); one(host, 23457, 250); one(host, 23458, 2000);
    return 0;
}
