/* What WSAPoll and select say, on Windows, of a socket whose peer has shut its
   output (a half closed connection), with and without room to write. Each line:
   the state; for each set of events asked, WSAPoll's result, what it reports
   and how long it took (200 ms asked); select's for writing; what send says.  */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <afunix.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char block[1000000];

static void die(const char *what) { printf("%s: %d\n", what, WSAGetLastError()); exit(1); }

static void bits(short r)
{
    printf("%s%s%s%s%s", r & POLLIN ? " IN" : "", r & POLLOUT ? " OUT" : "", r & POLLHUP ? " HUP" : "",
           r & POLLERR ? " ERR" : "", r & POLLNVAL ? " NVAL" : "");
    if (r == 0) printf(" -");
}

static void asked(SOCKET s, short events, const char *name)
{
    WSAPOLLFD p; p.fd = s; p.events = events; p.revents = 0;
    ULONGLONG t = GetTickCount64();
    int rc = WSAPoll(&p, 1, 200);
    printf(" | %s: %d", name, rc); bits(p.revents); printf(" %dms", (int)(GetTickCount64() - t));
}

static int writable(SOCKET s, int ms)
{
    fd_set w, x; struct timeval tv;
    FD_ZERO(&w); FD_ZERO(&x); FD_SET(s, &w); FD_SET(s, &x);
    tv.tv_sec = ms / 1000; tv.tv_usec = ms % 1000 * 1000;
    int rc = select(0, NULL, &w, &x, &tv);
    return rc < 0 ? -1 : (FD_ISSET(s, &w) ? 1 : 0) + (FD_ISSET(s, &x) ? 2 : 0);
}

static void pairOf(int family, SOCKET *a, SOCKET *b)
{
    SOCKET l = socket(family, SOCK_STREAM, 0);
    union { struct sockaddr sa; struct sockaddr_in in; struct sockaddr_un un; } u; int len;
    memset(&u, 0, sizeof(u)); u.sa.sa_family = (ADDRESS_FAMILY)family;
    if (family == AF_INET) { u.in.sin_addr.s_addr = htonl(INADDR_LOOPBACK); len = sizeof(u.in); }
    else { strcpy(u.un.sun_path, "probe.sock"); DeleteFileA("probe.sock"); len = sizeof(u.un); }
    if (bind(l, &u.sa, len) != 0) die("bind");
    if (listen(l, 1) != 0) die("listen");
    if (family == AF_INET) getsockname(l, &u.sa, &len);
    *b = socket(family, SOCK_STREAM, 0);
    if (connect(*b, &u.sa, len) != 0) die("connect");
    *a = accept(l, NULL, NULL);
    if (*a == INVALID_SOCKET) die("accept");
    closesocket(l);
    u_long on = 1; ioctlsocket(*a, FIONBIO, &on);
}

static long fill(SOCKET s)
{
    long all = 0; int idle = 0;
    while (idle < 3)
    {
        int n = send(s, block, sizeof(block), 0);
        if (n > 0) { all += n; idle = 0; continue; }
        idle++; Sleep(100);
    }
    return all;
}

static void look(const char *name, SOCKET s)
{
    printf("%-34s", name);
    asked(s, POLLOUT, "OUT"); asked(s, POLLIN, "IN"); asked(s, POLLIN | POLLOUT, "IN+OUT");
    ULONGLONG t = GetTickCount64();
    int w = writable(s, 200);
    printf(" | select: %d %dms", w, (int)(GetTickCount64() - t));
    int n = send(s, block, 1, 0);
    if (n < 0) printf(" | send: error %d\n", WSAGetLastError()); else printf(" | send: %d\n", n);
    fflush(stdout);
}

static DWORD WINAPI drain(void *arg)
{
    SOCKET s = *(SOCKET *)arg; static char in[1000000]; int n; long all = 0;
    Sleep(300);
    while (all < 200000000 && (n = recv(s, in, sizeof(in), 0)) > 0) all += n;
    return 0;
}

static void family(int f, const char *what)
{
    SOCKET a, b; char c;
    printf("== %s\n", what);
    pairOf(f, &a, &b);
    look("open, room", a);
    printf("(%ld bytes taken)\n", fill(a));
    look("open, full", a);
    closesocket(a); closesocket(b);

    pairOf(f, &a, &b);
    shutdown(b, SD_SEND); Sleep(200);
    look("half closed, room", a);
    recv(a, &c, 1, 0);
    look("half closed, its end read, room", a);
    fill(a);
    look("half closed, its end read, full", a);
    closesocket(a); closesocket(b);

    pairOf(f, &a, &b);
    fill(a);
    look("full", a);
    shutdown(b, SD_SEND); Sleep(200);
    look("half closed, its end not read, full", a);
    HANDLE h = CreateThread(NULL, 0, drain, &b, 0, NULL);
    ULONGLONG t = GetTickCount64();
    int w = writable(a, 5000);
    printf("the peer reads after 300 ms: select %d after %d ms\n", w, (int)(GetTickCount64() - t));
    look("half closed, the peer reads", a);
    closesocket(a); WaitForSingleObject(h, 5000); closesocket(b);

    pairOf(f, &a, &b);
    fill(a);
    closesocket(b); Sleep(200);                  /* with data not read: a reset */
    look("reset while full", a);
    closesocket(a);
}

int main(void)
{
    WSADATA d; WSAStartup(MAKEWORD(2, 2), &d);
    family(AF_INET, "TCP");
    family(AF_UNIX, "Unix");
    return 0;
}
