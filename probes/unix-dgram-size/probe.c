/*
 * P16 (e): what decides the size of a Unix-domain datagram, and what a
 * datagram bigger than the receiver's buffer does.
 *
 * For a socketpair and for two sockets bound to paths (the sender connected
 * to the receiver's path):
 *   1. the default SO_SNDBUF and SO_RCVBUF, and the largest SO_SNDBUF the
 *      system takes without root;
 *   2. for each size, a non-blocking send with the default buffers; then,
 *      if it failed, again after SO_SNDBUF = size + 4096 (and the read-back);
 *      then again after the receiver's SO_RCVBUF = size + 4096 as well;
 *   3. a datagram that fits the sender's buffer but not the receiver's, on an
 *      empty queue: the non-blocking send's result, then a blocking send with
 *      SO_SNDTIMEO 2 seconds (does it wait, and for how long?).
 * Plain sockets, no root.  Prints one line per measurement.
 */
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static char *buf;
static const int sizes[] = {2048, 2560, 4096, 8192, 16384, 65536, 65537,
                            131072, 212992, 400000, 1000000, 2000000, 4000000};
#define NSIZES (int)(sizeof sizes / sizeof sizes[0])
#define MAXSIZE 16000000

static const char *ename(int e)
{
    switch (e) {
    case 0: return "ok";
    case EMSGSIZE: return "EMSGSIZE";
    case ENOBUFS: return "ENOBUFS";
    case EAGAIN: return "EAGAIN";
    case EINVAL: return "EINVAL";
    case ENOMEM: return "ENOMEM";
    case EPERM: return "EPERM";
    default: { static char b[32]; snprintf(b, sizeof b, "errno %d", e); return b; }
    }
}

static int getint(int fd, int opt)
{
    int v = -1; socklen_t l = sizeof v;
    if (getsockopt(fd, SOL_SOCKET, opt, &v, &l) != 0) return -errno;
    return v;
}

static int setint(int fd, int opt, int v)
{
    return setsockopt(fd, SOL_SOCKET, opt, &v, sizeof v) == 0 ? 0 : errno;
}

static void nonblock(int fd, int on)
{
    int f = fcntl(fd, F_GETFL);
    fcntl(fd, F_SETFL, on ? (f | O_NONBLOCK) : (f & ~O_NONBLOCK));
}

static int trysend(int fd, int n)
{
    ssize_t r = send(fd, buf, n, 0);
    if (r == n) return 0;
    if (r >= 0) return -1;          /* short: never seen for datagrams */
    return errno;
}

static void drain(int fd)
{
    nonblock(fd, 1);
    while (recv(fd, buf, MAXSIZE, 0) >= 0) ;
}

static char pathA[108], pathB[108];

/* kind 0: socketpair; kind 1: two sockets bound to paths, s connected to r */
static int make(int kind, int *s, int *r)
{
    if (kind == 0) {
        int sv[2];
        if (socketpair(AF_UNIX, SOCK_DGRAM, 0, sv) != 0) return errno;
        *s = sv[0]; *r = sv[1];
        return 0;
    }
    struct sockaddr_un a, b;
    memset(&a, 0, sizeof a); memset(&b, 0, sizeof b);
    a.sun_family = b.sun_family = AF_UNIX;
    strcpy(a.sun_path, pathA); strcpy(b.sun_path, pathB);
    unlink(pathA); unlink(pathB);
    *s = socket(AF_UNIX, SOCK_DGRAM, 0);
    *r = socket(AF_UNIX, SOCK_DGRAM, 0);
    if (*s < 0 || *r < 0) return errno;
    if (bind(*s, (struct sockaddr *)&a, sizeof a) != 0) return errno;
    if (bind(*r, (struct sockaddr *)&b, sizeof b) != 0) return errno;
    if (connect(*s, (struct sockaddr *)&b, sizeof b) != 0) return errno;
    return 0;
}

static void finish(int kind, int s, int r)
{
    close(s); close(r);
    if (kind == 1) { unlink(pathA); unlink(pathB); }
}

static void largest_sndbuf(int kind)
{
    int s, r;
    if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
    long lo = 0, hi = 1L << 30;       /* largest v that setsockopt takes */
    while (lo < hi) {
        long mid = (lo + hi + 1) / 2;
        if (setint(s, SO_SNDBUF, (int)mid) == 0) lo = mid; else hi = mid - 1;
    }
    setint(s, SO_SNDBUF, (int)lo);
    long lor = 0; hi = 1L << 30;
    while (lor < hi) {
        long mid = (lor + hi + 1) / 2;
        if (setint(r, SO_RCVBUF, (int)mid) == 0) lor = mid; else hi = mid - 1;
    }
    setint(r, SO_RCVBUF, (int)lor);
    printf("  largest SO_SNDBUF taken %ld (read back %d); largest SO_RCVBUF taken %ld (read back %d)\n",
           lo, getint(s, SO_SNDBUF), lor, getint(r, SO_RCVBUF));
    finish(kind, s, r);
}

static void sizes_table(int kind)
{
    for (int i = 0; i < NSIZES; i++) {
        int n = sizes[i], s, r;
        if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
        nonblock(s, 1);
        int e1 = trysend(s, n);
        printf("  %8d: default %-8s", n, ename(e1));
        if (e1 != 0) {
            int se = setint(s, SO_SNDBUF, n + 4096);
            int e2 = trysend(s, n);
            printf(" | SO_SNDBUF=%d (%s, reads %d) %-8s", n + 4096,
                   se ? ename(se) : "taken", getint(s, SO_SNDBUF), ename(e2));
            if (e2 != 0) {
                int re = setint(r, SO_RCVBUF, n + 4096);
                int e3 = trysend(s, n);
                printf(" | +SO_RCVBUF=%d (%s, reads %d) %s", n + 4096,
                       re ? ename(re) : "taken", getint(r, SO_RCVBUF), ename(e3));
                if (e3 == 0) {
                    ssize_t got = recv(r, buf, MAXSIZE, MSG_DONTWAIT);
                    printf(" recv %zd", got);
                }
            } else {
                ssize_t got = recv(r, buf, MAXSIZE, MSG_DONTWAIT);
                printf(" recv %zd", got);
            }
        } else {
            ssize_t got = recv(r, buf, MAXSIZE, MSG_DONTWAIT);
            printf(" recv %zd", got);
        }
        printf("\n");
        finish(kind, s, r);
    }
}

/* A datagram the sender's buffer takes but the receiver's does not. */
static void bigger_than_receiver(int kind)
{
    for (int i = 0; i < NSIZES; i++) {
        int n = sizes[i], s, r;
        if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
        int rcv = getint(r, SO_RCVBUF);
        if (n <= rcv) { finish(kind, s, r); continue; }
        setint(s, SO_SNDBUF, n + 4096);
        nonblock(s, 1);
        int e1 = trysend(s, n);
        printf("  %8d > receiver's %d (sender's %d): non-blocking %s", n, rcv,
               getint(s, SO_SNDBUF), ename(e1));
        if (e1 == 0) {
            ssize_t got = recv(r, buf, MAXSIZE, MSG_DONTWAIT);
            printf(", recv %zd\n", got);
            finish(kind, s, r);
            continue;
        }
        nonblock(s, 0);
        struct timeval tv = {2, 0};
        setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
        struct timeval t0, t1;
        gettimeofday(&t0, NULL);
        int e2 = trysend(s, n);
        gettimeofday(&t1, NULL);
        double secs = (t1.tv_sec - t0.tv_sec) + (t1.tv_usec - t0.tv_usec) / 1e6;
        printf("; blocking (SO_SNDTIMEO 2 s) %s after %.2f s", ename(e2), secs);
        /* is the queue empty?  a smaller datagram still goes? */
        nonblock(s, 1);
        int e3 = trysend(s, 100);
        printf("; then 100 bytes %s", ename(e3));
        drain(r);
        printf("\n");
        finish(kind, s, r);
    }
}

/* The largest datagram sent, by bisection: with the default buffers, and
 * with the sender's SO_SNDBUF and the receiver's SO_RCVBUF at their largest. */
static void largest_datagram(int kind)
{
    for (int raise = 0; raise < 2; raise++) {
        int s, r;
        if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
        if (raise) {
            for (long v = 1L << 30; v >= 1024; v -= v / 8 + 1)
                if (setint(s, SO_SNDBUF, (int)v) == 0) break;
            for (long v = 1L << 30; v >= 1024; v -= v / 8 + 1)
                if (setint(r, SO_RCVBUF, (int)v) == 0) break;
        }
        nonblock(s, 1);
        long lo = 0, hi = MAXSIZE;
        int lastErr = 0;
        while (lo < hi) {
            long mid = (lo + hi + 1) / 2;
            int e = trysend(s, (int)mid);
            if (e == 0) { lo = mid; drain(r); nonblock(r, 0); }
            else { hi = mid - 1; lastErr = e; }
        }
        printf("  largest datagram, %s buffers (SO_SNDBUF %d, SO_RCVBUF %d): %ld; one byte more: %s\n",
               raise ? "largest" : "default", getint(s, SO_SNDBUF), getint(r, SO_RCVBUF), lo,
               ename(lastErr));
        finish(kind, s, r);
    }
}

/* A full queue, and a datagram bigger than the room left but not than the
 * receiver's whole buffer: what does each say, non-blocking and blocking? */
static void full_queue(int kind)
{
    int s, r;
    if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
    nonblock(s, 1);
    int n = 0, e;
    while ((e = trysend(s, 512)) == 0 && n < 100000) n++;
    printf("  full queue: %d datagrams of 512 queued, then non-blocking %s", n, ename(e));
    nonblock(s, 0);
    struct timeval tv = {2, 0}, t0, t1;
    setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    gettimeofday(&t0, NULL);
    e = trysend(s, 512);
    gettimeofday(&t1, NULL);
    printf("; blocking (SO_SNDTIMEO 2 s) %s after %.2f s\n", ename(e),
           (t1.tv_sec - t0.tv_sec) + (t1.tv_usec - t0.tv_usec) / 1e6);
    finish(kind, s, r);

    /* partly full: half of the receiver's buffer used, then a datagram of
       three quarters of it (fits the empty buffer, not the room left) */
    if (make(kind, &s, &r) != 0) return;
    int rcv = getint(r, SO_RCVBUF);
    setint(s, SO_SNDBUF, rcv * 2 + 4096);
    nonblock(s, 1);
    int used = 0;
    while (used + 512 <= rcv / 2 && trysend(s, 512) == 0) used += 512;
    int big = rcv * 3 / 4;
    e = trysend(s, big);
    printf("  partly full (%d of %d used): %d bytes non-blocking %s", used, rcv, big, ename(e));
    if (e != 0) {
        nonblock(s, 0);
        setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
        gettimeofday(&t0, NULL);
        e = trysend(s, big);
        gettimeofday(&t1, NULL);
        printf("; blocking %s after %.2f s", ename(e),
               (t1.tv_sec - t0.tv_sec) + (t1.tv_usec - t0.tv_usec) / 1e6);
        drain(r);
        nonblock(s, 1);
        printf("; after the receiver read all: %s", ename(trysend(s, big)));
    }
    printf("\n");
    finish(kind, s, r);
}

/* Rony's addition (12/12/2026): the receiver raises its SO_RCVBUF to the
 * largest the system takes. With it, is there still a datagram the sender
 * can send (not EMSGSIZE) that the receiver never takes (ENOBUFS on an empty
 * queue)? For the sender's SO_SNDBUF at its largest, and at the receiver's
 * size: the largest that goes, and the largest the sender takes at all. */
static long largestTaken(int fd, int opt)
{
    long lo = 0, hi = 1L << 30;
    while (lo < hi) {
        long mid = (lo + hi + 1) / 2;
        if (setint(fd, opt, (int)mid) == 0) lo = mid; else hi = mid - 1;
    }
    setint(fd, opt, (int)lo);
    return lo;
}

static void band(int kind)
{
    for (int same = 0; same < 2; same++) {
        int s, r;
        if (make(kind, &s, &r) != 0) { printf("  make failed\n"); return; }
        largestTaken(r, SO_RCVBUF);
        if (same) setint(s, SO_SNDBUF, getint(r, SO_RCVBUF));
        else largestTaken(s, SO_SNDBUF);
        nonblock(s, 1);
        long lo = 0, hi = MAXSIZE;              /* largest that goes */
        while (lo < hi) {
            long mid = (lo + hi + 1) / 2;
            if (trysend(s, (int)mid) == 0) { lo = mid; drain(r); } else hi = mid - 1;
        }
        long ok = lo;
        lo = 0; hi = MAXSIZE;                   /* largest that is not EMSGSIZE */
        int seen = 0;
        while (lo < hi) {
            long mid = (lo + hi + 1) / 2;
            int e = trysend(s, (int)mid);
            if (e == 0) drain(r);
            if (e != EMSGSIZE) { lo = mid; if (e) seen = e; } else hi = mid - 1;
        }
        printf("  receiver's SO_RCVBUF %d, sender's SO_SNDBUF %d (%s): largest that goes %ld; largest not EMSGSIZE %ld%s%s\n",
               getint(r, SO_RCVBUF), getint(s, SO_SNDBUF), same ? "the receiver's" : "its largest", ok, lo,
               lo > ok ? "; between them: " : " (no band)", lo > ok ? ename(seen ? seen : ENOBUFS) : "");
        finish(kind, s, r);
    }
}

int main(void)
{
    buf = malloc(MAXSIZE);
    memset(buf, 'x', MAXSIZE);
    const char *t = getenv("TMPDIR");
    if (t == NULL || strlen(t) > 60) t = "/tmp";
    snprintf(pathA, sizeof pathA, "%s/ud-a-%d", t, (int)getpid());
    snprintf(pathB, sizeof pathB, "%s/ud-b-%d", t, (int)getpid());
    for (int kind = 0; kind < 2; kind++) {
        int s, r, e = make(kind, &s, &r);
        printf("== %s ==\n", kind ? "sockets bound to paths" : "socketpair");
        if (e) { printf("  make: %s\n", ename(e)); continue; }
        printf("  default SO_SNDBUF %d, SO_RCVBUF %d (sender); SO_SNDBUF %d, SO_RCVBUF %d (receiver)\n",
               getint(s, SO_SNDBUF), getint(s, SO_RCVBUF), getint(r, SO_SNDBUF), getint(r, SO_RCVBUF));
        finish(kind, s, r);
        largest_sndbuf(kind);
        printf(" sizes (non-blocking send):\n");
        sizes_table(kind);
        printf(" bigger than the receiver's buffer:\n");
        bigger_than_receiver(kind);
        printf(" largest:\n");
        largest_datagram(kind);
        printf(" full:\n");
        full_queue(kind);
        printf(" band (the receiver at its largest):\n");
        band(kind);
    }
    return 0;
}
