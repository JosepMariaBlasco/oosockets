/* What OpenBSD and DragonFly say of a socket that listens, and of IPv4 on a
   socket of IPv6: for oosockets.cpp's handleKind and server_listen.
   cc listening.c && ./a.out */
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

static void acceptconn(const char *what, int fd)
{
    int on = -7, e;
    socklen_t len = sizeof(on);
    int rc = getsockopt(fd, SOL_SOCKET, SO_ACCEPTCONN, &on, &len);
    e = errno;
    printf("%-28s SO_ACCEPTCONN: rc %d value %d len %d errno %s\n", what, rc, on, (int)len, rc ? strerror(e) : "-");
}

/* accept on a socket that does not block: EWOULDBLOCK if it listens, EINVAL if
   not (a client that waits would be taken: so only where nothing is ready) */
static void tryAccept(const char *what, int fd)
{
    fcntl(fd, F_SETFL, O_NONBLOCK);
    struct pollfd p = {fd, POLLIN, 0};
    int n = poll(&p, 1, 0);
    int c = accept(fd, NULL, NULL);
    printf("%-28s poll %d revents %x; accept %d errno %s\n", what, n, p.revents, c, c < 0 ? strerror(errno) : "-");
    if (c >= 0) close(c);
}

/* connect to an address of another family: what each kind answers, and
   whether the socket is still good */
static void tryConnect(const char *what, int fd)
{
    struct sockaddr sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_family = AF_UNSPEC;
    sa.sa_len = sizeof(sa);
    int rc = connect(fd, &sa, sizeof(sa));
    printf("%-28s connect AF_UNSPEC: %d errno %s\n", what, rc, rc ? strerror(errno) : "-");
}

int main(void)
{
    struct sockaddr_in a;
    memset(&a, 0, sizeof(a));
    a.sin_len = sizeof(a); a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    int l = socket(AF_INET, SOCK_STREAM, 0), f = socket(AF_INET, SOCK_STREAM, 0), b = socket(AF_INET, SOCK_STREAM, 0);
    bind(l, (struct sockaddr *)&a, sizeof(a)); bind(b, (struct sockaddr *)&a, sizeof(a));
    acceptconn("TCP, bound", l);
    listen(l, 128);
    struct sockaddr_un u;
    memset(&u, 0, sizeof(u));
    u.sun_family = AF_UNIX; snprintf(u.sun_path, sizeof(u.sun_path), "/tmp/probe-%d.sock", (int)getpid());
    u.sun_len = SUN_LEN(&u);
    int ul = socket(AF_UNIX, SOCK_STREAM, 0), uf = socket(AF_UNIX, SOCK_STREAM, 0);
    bind(ul, (struct sockaddr *)&u, SUN_LEN(&u)); listen(ul, 5);
    acceptconn("TCP, listening", l); acceptconn("TCP, new", f); acceptconn("TCP, bound", b);
    acceptconn("Unix, listening", ul); acceptconn("Unix, new", uf);
    tryAccept("TCP, listening", l); tryAccept("TCP, new", f); tryAccept("TCP, bound", b);
    tryAccept("Unix, listening", ul); tryAccept("Unix, new", uf);
    tryConnect("TCP, listening", l); tryConnect("TCP, new", f); tryConnect("TCP, bound", b);
    tryConnect("Unix, listening", ul); tryConnect("Unix, new", uf);
    tryAccept("TCP, listening, after", l); tryAccept("Unix, listening, after", ul);
    unlink(u.sun_path);

    int s6 = socket(AF_INET6, SOCK_STREAM, 0), v = 0;
    int rc = setsockopt(s6, IPPROTO_IPV6, IPV6_V6ONLY, &v, sizeof(v));
    printf("IPV6_V6ONLY 0: %d errno %s; ", rc, rc ? strerror(errno) : "-");
    socklen_t len = sizeof(v); v = -7;
    rc = getsockopt(s6, IPPROTO_IPV6, IPV6_V6ONLY, &v, &len);
    printf("read back: rc %d value %d\n", rc, v);
    return 0;
}
