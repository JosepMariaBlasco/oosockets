/* What shutdown(SHUT_RD) does, system by system (ooSockets' P9,
   TCPSocket~shutdownInput). Two ends on the loopback, A and its peer P; A
   shuts its input down, in four cases, and the probe prints what A's reads,
   A's poll, P's writes and P's reads then see.
     cc -Wall -o probe probe.c        (Solaris, illumos: -lsocket -lnsl)
     cl probe.c ws2_32.lib            (Windows)                             */
#include <stdio.h>
#include <string.h>
#include <errno.h>
#ifdef _WIN32
  #include <winsock2.h>
  #include <ws2tcpip.h>
  #include <windows.h>
  typedef int socklen_t;
  typedef SSIZE_T ssize_t;
  typedef SOCKET sock_t;
  #define poll WSAPoll
  #define close closesocket
  #define write(fd, p, n) send(fd, p, (int)(n), 0)
  #define read(fd, p, n) recv(fd, p, (int)(n), 0)
  #define SHUT_RD SD_RECEIVE
  #undef errno
  #define errno WSAGetLastError()
  static const char *text(int e) { static char b[40]; snprintf(b, sizeof b, "WSA error %d", e); return b; }
  static void pause_ms(int ms) { Sleep(ms); }
  static void nonblock(sock_t fd, int on) { u_long mode = on ? 1 : 0; ioctlsocket(fd, FIONBIO, &mode); }
#else
  #include <unistd.h>
  #include <fcntl.h>
  #include <poll.h>
  #include <time.h>
  #include <signal.h>
  #include <sys/types.h>
  #include <sys/socket.h>
  #include <netinet/in.h>
  #include <arpa/inet.h>
  typedef int sock_t;
  #define text strerror
  static void pause_ms(int ms) { struct timespec t = { ms / 1000, (ms % 1000) * 1000000L }; nanosleep(&t, NULL); }
  static void nonblock(sock_t fd, int on)
  {
      int f = fcntl(fd, F_GETFL, 0);
      fcntl(fd, F_SETFL, on ? (f | O_NONBLOCK) : (f & ~O_NONBLOCK));
  }
#endif

static char chunk[65536];

/* One non-blocking read of fd: "n bytes", "0 (end)", "would block", or the error. */
static const char *readOnce(sock_t fd)
{
    static char b[100];
    ssize_t n = read(fd, chunk, sizeof chunk);
    int e = errno;
    if (n > 0) snprintf(b, sizeof b, "%ld bytes", (long)n);
    else if (n == 0) snprintf(b, sizeof b, "0 (end)");
#ifdef _WIN32
    else if (e == WSAEWOULDBLOCK) snprintf(b, sizeof b, "would block");
#else
    else if (e == EAGAIN || e == EWOULDBLOCK) snprintf(b, sizeof b, "would block");
#endif
    else snprintf(b, sizeof b, "error %d (%s)", e, text(e));
    return b;
}

static const char *pollOf(sock_t fd)
{
    static char b[60];
    struct pollfd pf = { fd, POLLIN, 0 };
    int r = poll(&pf, 1, 0);
    snprintf(b, sizeof b, "%d%s%s%s%s", r, (pf.revents & POLLIN) ? " IN" : "", (pf.revents & POLLHUP) ? " HUP" : "",
             (pf.revents & POLLERR) ? " ERR" : "", (pf.revents & POLLNVAL) ? " NVAL" : "");
    return b;
}

/* P writes for up to about 2 s without waiting: how much went, and how it ended. */
static const char *flood(sock_t p)
{
    static char b[120];
    long total = 0; int stalls = 0; const char *end = "still taking it after 2 s";
    char eb[80];
    for (int i = 0; i < 400; i++)
    {
        ssize_t n = write(p, chunk, sizeof chunk);
        if (n > 0) { total += n; stalls = 0; if (total > 64L * 1024 * 1024) { end = "64 MiB taken"; break; } continue; }
        int e = errno;
#ifdef _WIN32
        int block = e == WSAEWOULDBLOCK;
#else
        int block = e == EAGAIN || e == EWOULDBLOCK;
#endif
        if (!block) { snprintf(eb, sizeof eb, "error %d (%s)", e, text(e)); end = eb; break; }
        if (++stalls >= 10) { end = "blocked (window full)"; break; }
        pause_ms(50);
    }
    snprintf(b, sizeof b, "%ld bytes, %s", total, end);
    return b;
}

enum { PENDING = 1, LATER = 2, FLOOD = 4, A_WRITES = 8 };

static void run(const char *name, int how)
{
    sock_t l = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in sa; memset(&sa, 0, sizeof sa);
    sa.sin_family = AF_INET; sa.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    socklen_t len = sizeof sa;
    if (bind(l, (struct sockaddr *)&sa, sizeof sa) != 0 || listen(l, 5) != 0 || getsockname(l, (struct sockaddr *)&sa, &len) != 0)
    { printf("%s: setup failed: %s\n", name, text(errno)); return; }
    sock_t a = socket(AF_INET, SOCK_STREAM, 0);
    if (connect(a, (struct sockaddr *)&sa, sizeof sa) != 0) { printf("%s: connect failed: %s\n", name, text(errno)); return; }
    sock_t p = accept(l, NULL, NULL);
    nonblock(a, 1); nonblock(p, 1);
    printf("%s\n", name);
    if (how & PENDING)
    {
        write(p, chunk, 1000);
        pause_ms(200);
    }
    int rc = shutdown(a, SHUT_RD);
    int e = errno;
    printf("  shutdown(SHUT_RD): %s\n", rc == 0 ? "0" : text(e));
    printf("  A poll: %s; A reads: %s; A reads again: ", pollOf(a), readOnce(a));
    printf("%s\n", readOnce(a));
    if (how & LATER)
    {
        ssize_t n = write(p, chunk, 1000);
        printf("  P writes 1000: %ld\n", (long)n);
        pause_ms(300);
        printf("  A poll: %s; A reads: %s\n", pollOf(a), readOnce(a));
        n = write(p, chunk, 1000);
        e = errno;
        pause_ms(300);
        printf("  P writes 1000 more: %ld%s%s\n", (long)n, n < 0 ? " " : "", n < 0 ? text(e) : "");
        n = write(p, chunk, 1000);
        e = errno;
        printf("  P writes 1000 more again: %ld%s%s\n", (long)n, n < 0 ? " " : "", n < 0 ? text(e) : "");
    }
    if (how & FLOOD)
    {
        printf("  P floods: %s\n", flood(p));
        printf("  A poll: %s; A reads: %s\n", pollOf(a), readOnce(a));
    }
    if (how & A_WRITES)
    {
        ssize_t n = write(a, "hello", 5);
        e = errno;
        pause_ms(300);
        printf("  A writes 5: %ld%s%s; P poll: %s; P reads: ", (long)n, n < 0 ? " " : "", n < 0 ? text(e) : "", pollOf(p));
        printf("%s\n", readOnce(p));
    }
    fflush(stdout);
    close(a); close(p); close(l);
}

int main(void)
{
#ifdef _WIN32
    WSADATA wsa; WSAStartup(MAKEWORD(2, 2), &wsa);
#else
    signal(SIGPIPE, SIG_IGN);
#endif
    memset(chunk, 'x', sizeof chunk);
    run("1 nothing pending; P writes after; A writes", LATER | A_WRITES);
    run("2 1000 bytes pending when shut; A writes", PENDING | A_WRITES);
    run("3 nothing pending; P floods", FLOOD | A_WRITES);
    run("4 1000 pending; P writes after; P floods", PENDING | LATER | FLOOD | A_WRITES);
    return 0;
}
