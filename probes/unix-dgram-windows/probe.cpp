// What Windows' AF_UNIX stream sockets would give a UnixDatagramSocket made
// over them (R6): one listener on the path, a sender that connects.
// cl /EHsc /O2 probe.cpp ws2_32.lib       (or MinGW)
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0A00
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <vector>
#include <thread>
#include <atomic>
#include <chrono>
#ifndef SIO_AF_UNIX_GETPEERPID
#define SIO_AF_UNIX_GETPEERPID _WSAIOR(IOC_VENDOR, 256)
#endif
#ifndef SOMAXCONN_HINT
#define SOMAXCONN_HINT(b) (-(b))
#endif
struct UnixAddr { ADDRESS_FAMILY sun_family; char sun_path[108]; };
typedef std::chrono::steady_clock Clock;
static double since(Clock::time_point t) { return std::chrono::duration<double>(Clock::now() - t).count(); }
static std::string dir;
static int counter = 0;
static std::string newPath() { return dir + "r6-" + std::to_string(GetCurrentProcessId()) + "-" + std::to_string(++counter) + ".sock"; }
static UnixAddr addr(const std::string &p) { UnixAddr a; memset(&a, 0, sizeof a); a.sun_family = AF_UNIX; strncpy(a.sun_path, p.c_str(), 107); return a; }
static void nonblock(SOCKET s, bool on) { u_long v = on; ioctlsocket(s, FIONBIO, &v); }
static SOCKET listenOn(const std::string &p, int backlog)
{
    SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0);
    UnixAddr a = addr(p);
    if (bind(s, (sockaddr *)&a, sizeof a) || listen(s, backlog)) { printf("  listen failed %d\n", WSAGetLastError()); exit(1); }
    return s;
}
static SOCKET dial(const std::string &p, int *err = nullptr)
{
    SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0);
    UnixAddr a = addr(p);
    if (connect(s, (sockaddr *)&a, sizeof a)) { int e = WSAGetLastError(); if (err) *err = e; closesocket(s); return INVALID_SOCKET; }
    if (err) *err = 0;
    return s;
}
static bool readable(SOCKET s, int ms) { fd_set f; FD_ZERO(&f); FD_SET(s, &f); timeval t = {ms / 1000, (ms % 1000) * 1000}; return select(0, &f, 0, 0, &t) == 1; }
static bool readAll(SOCKET s, char *b, int n) { while (n > 0) { int r = recv(s, b, n, 0); if (r <= 0) return false; b += r; n -= r; } return true; }
static bool sendAll(SOCKET s, const char *b, int n) { while (n > 0) { int r = send(s, b, n, 0); if (r <= 0) return false; b += r; n -= r; } return true; }
static long long drain(SOCKET s, int *err)     // to the end; err 0 at EOF
{
    std::vector<char> b(1 << 20); long long got = 0;
    for (;;) {
        if (!readable(s, 3000)) { *err = -1; return got; }
        int r = recv(s, b.data(), (int)b.size(), 0);
        if (r == 0) { *err = 0; return got; }
        if (r < 0) { *err = WSAGetLastError(); return got; }
        got += r;
    }
}
static ULONG peerPid(SOCKET s, int *err)
{
    ULONG pid = 0; DWORD n = 0;
    *err = WSAIoctl(s, SIO_AF_UNIX_GETPEERPID, 0, 0, &pid, sizeof pid, &n, 0, 0) ? WSAGetLastError() : 0;
    return pid;
}
static PROCESS_INFORMATION child(const char *exe, const std::string &args)
{
    std::string c = std::string("\"") + exe + "\" " + args; STARTUPINFOA si; memset(&si, 0, sizeof si); si.cb = sizeof si; PROCESS_INFORMATION pi; memset(&pi, 0, sizeof pi);
    if (!CreateProcessA(0, &c[0], 0, 0, FALSE, 0, 0, 0, &si, &pi)) printf("  CreateProcess failed %lu\n", GetLastError());
    return pi;
}

int main(int argc, char **argv)
{
    setvbuf(stdout, 0, _IONBF, 0);
    WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
    if (argc > 4) {        // child: PATH BYTES HOW: connect, send, end in one of the ways of 11
        std::string how = argv[4]; SOCKET s = dial(argv[2]); std::vector<char> b(atoi(argv[3]), 'c'); nonblock(s, true);
        int r = send(s, b.data(), (int)b.size(), 0); if (r != (int)b.size()) return 1;
        if (how.find("shutdown") != std::string::npos) shutdown(s, SD_SEND);
        if (how.find("close") != std::string::npos) closesocket(s);
        if (how.find("cleanup") != std::string::npos) WSACleanup();
        if (how.find("kill") != std::string::npos) TerminateProcess(GetCurrentProcess(), 0);
        return 0;
    }
    char tmp[MAX_PATH + 1]; dir.assign(tmp, GetTempPathA(sizeof tmp, tmp));

    printf("== 1. which types AF_UNIX has\n");
    struct { const char *n; int t; } types[] = {{"STREAM", SOCK_STREAM}, {"DGRAM", SOCK_DGRAM}, {"SEQPACKET", SOCK_SEQPACKET}, {"RAW", SOCK_RAW}};
    for (auto &t : types) { SOCKET s = socket(AF_UNIX, t.t, 0); printf("  %-9s %s %d\n", t.n, s == INVALID_SOCKET ? "no" : "YES", s == INVALID_SOCKET ? WSAGetLastError() : 0); if (s != INVALID_SOCKET) closesocket(s); }

    printf("== 2. sent (one non-blocking send) and closed before the accept: what arrives\n");
    int sizes[] = {0, 1, 1000, 8192, 65536, 262144, 1048576, 4194304, 16777216};
    for (int n : sizes) for (int how = 0; how < 2; how++) {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN), c = dial(p); nonblock(c, true);
        std::vector<char> b(n + 1, 'x'); int r = send(c, b.data(), n, 0), e = r < 0 ? WSAGetLastError() : 0;
        if (how) shutdown(c, SD_SEND);
        closesocket(c);
        SOCKET a = accept(l, 0, 0); int de = 0; long long got = a == INVALID_SOCKET ? -1 : drain(a, &de);
        printf("  %9d bytes%s: send %d (error %d), arrived %lld, end %d\n", n, how ? " + shutdown" : "", r, e, got, de);
        closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 3. how many connections wait, and the error after them\n");
    int backs[] = {1, 5, 200, SOMAXCONN, SOMAXCONN_HINT(1000), SOMAXCONN_HINT(65535)};
    for (int bl : backs) for (int closed = 0; closed < 2; closed++) {
        std::string p = newPath(); SOCKET l = listenOn(p, bl); std::vector<SOCKET> v; int n = 0, e = 0; Clock::time_point t = Clock::now();
        while (n < 5000) { SOCKET c = dial(p, &e); if (c == INVALID_SOCKET) break; send(c, "abcd", 4, 0); if (closed) closesocket(c); else v.push_back(c); n++; }
        double took = since(t); int accepted = 0, whole = 0; nonblock(l, true);
        for (;;) { SOCKET a = accept(l, 0, 0); if (a == INVALID_SOCKET) break; nonblock(a, false); accepted++; char x[4]; if (readable(a, 1000) && readAll(a, x, 4)) whole++; closesocket(a); }
        printf("  backlog %11d, clients %s: %d connected, then error %d (%.3f s); accepted %d, whole %d\n", bl, closed ? "closed" : "open  ", n, e, took, accepted, whole);
        for (SOCKET c : v) closesocket(c);
        closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 4. order: one sender, a connection for each datagram\n");
    {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); int N = 20000; std::atomic<int> retries{0};
        std::thread th([&] { for (int i = 0; i < N; i++) { int e; SOCKET c; while ((c = dial(p, &e)) == INVALID_SOCKET) { retries++; Sleep(1); } send(c, (char *)&i, 4, 0); closesocket(c); } });
        int bad = 0, lost = 0;
        for (int i = 0; i < N; i++) { SOCKET a = accept(l, 0, 0); int g = -1; if (!readAll(a, (char *)&g, 4)) lost++; else if (g != i) bad++; closesocket(a); }
        th.join(); printf("  %d datagrams: %d out of order, %d empty, %d connects refused and tried again\n", N, bad, lost, retries.load());
        closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 5. cost of a datagram, sender and receiver in two threads\n");
    int costs[] = {100, 8192, 65000};
    for (int n : costs) {
        int N = 20000; std::vector<char> sb(n, 's'), rb(n); std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN);
        Clock::time_point t = Clock::now(); std::atomic<int> retries{0};
        std::thread a([&] { for (int i = 0; i < N; i++) { int e; SOCKET c; while ((c = dial(p, &e)) == INVALID_SOCKET) { retries++; Sleep(0); } sendAll(c, sb.data(), n); closesocket(c); } });
        int ok = 0; for (int i = 0; i < N; i++) { SOCKET c = accept(l, 0, 0); ok += readAll(c, rb.data(), n); closesocket(c); } a.join();
        double one = since(t) / N * 1e6;
        t = Clock::now(); SOCKET c = dial(p), s = accept(l, 0, 0);
        std::thread b([&] { for (int i = 0; i < N; i++) { sendAll(c, (char *)&n, 4); sendAll(c, sb.data(), n); } });
        int ok2 = 0; for (int i = 0; i < N; i++) { int g; ok2 += readAll(s, (char *)&g, 4) && readAll(s, rb.data(), g); } b.join();
        double kept = since(t) / N * 1e6; closesocket(c); closesocket(s);
        SOCKET u = socket(AF_INET, SOCK_DGRAM, 0), v = socket(AF_INET, SOCK_DGRAM, 0); sockaddr_in in; memset(&in, 0, sizeof in); in.sin_family = AF_INET; in.sin_addr.s_addr = htonl(INADDR_LOOPBACK); bind(u, (sockaddr *)&in, sizeof in); int il = sizeof in; getsockname(u, (sockaddr *)&in, &il);
        t = Clock::now(); for (int i = 0; i < N; i++) { sendto(v, sb.data(), n, 0, (sockaddr *)&in, il); recv(u, rb.data(), n, 0); }
        double udp = since(t) / N * 1e6; closesocket(u); closesocket(v);
        printf("  %5d bytes: a connection each %.1f us (%d whole, %d refused first); one kept %.1f us (%d whole); UDP on 127.0.0.1, one thread %.1f us\n", n, one, ok, retries.load(), kept, ok2, udp);
        closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 6. the sender's process id, as the receiver is told it\n");
    for (int how = 0; how < 3; how++) {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); ULONG want = GetCurrentProcessId(); DWORD code = 0;
        SOCKET c = INVALID_SOCKET;
        if (how < 2) { c = dial(p); send(c, "abcd", 4, 0); if (how) { closesocket(c); c = INVALID_SOCKET; } }
        else { PROCESS_INFORMATION pi = child(argv[0], "send \"" + p + "\" 100000 leave"); want = pi.dwProcessId; WaitForSingleObject(pi.hProcess, 20000); GetExitCodeProcess(pi.hProcess, &code); CloseHandle(pi.hProcess); CloseHandle(pi.hThread); }
        SOCKET a = accept(l, 0, 0); int e; ULONG pid = peerPid(a, &e); int de; if (c != INVALID_SOCKET) shutdown(c, SD_SEND); long long got = drain(a, &de);
        printf("  %s: %s (error %d), %lld bytes, end %d%s\n", how == 0 ? "client open" : how == 1 ? "client closed" : "process ended (100000 bytes)", pid == want ? "right" : "WRONG", e, got, de, code ? ", child's send was partial" : "");
        if (c != INVALID_SOCKET) closesocket(c);
        closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 7. waiting on the listener\n");
    {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); bool before = readable(l, 0); SOCKET c = dial(p); bool conn = readable(l, 1000); send(c, "abcd", 4, 0);
        u_long av = 0; int r = ioctlsocket(l, FIONREAD, &av), e = r ? WSAGetLastError() : 0;
        WSAPOLLFD f = {l, POLLIN, 0}; int pr = WSAPoll(&f, 1, 0);
        printf("  select: empty %d, a connection %d; WSAPoll %d revents %x; FIONREAD %d error %d, %lu\n", before, conn, pr, f.revents, r, e, av);
        // a listener connected as a client too (one socket for both)?
        std::string q = newPath(); SOCKET l2 = listenOn(q, 5); UnixAddr a = addr(q); int cr = connect(l, (sockaddr *)&a, sizeof a);
        printf("  the listener itself connects: %d error %d\n", cr, cr ? WSAGetLastError() : 0);
        closesocket(l2); DeleteFileA(q.c_str()); closesocket(c); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 8. a sender's name, by getpeername, when it is bound first; its cost\n");
    {
        std::string p = newPath(), q = newPath(); SOCKET l = listenOn(p, SOMAXCONN); SOCKET c = socket(AF_UNIX, SOCK_STREAM, 0); UnixAddr a = addr(q), b = addr(p); int br = bind(c, (sockaddr *)&a, sizeof a), be = br ? WSAGetLastError() : 0;
        int cr = connect(c, (sockaddr *)&b, sizeof b), ce = cr ? WSAGetLastError() : 0;
        nonblock(l, true); SOCKET s = accept(l, 0, 0); UnixAddr g; memset(&g, 0, sizeof g); int gl = sizeof g; int gr = getpeername(s, (sockaddr *)&g, &gl);
        printf("  bind %d (%d), connect %d (%d), getpeername %d: %s\n", br, be, cr, ce, gr, q == g.sun_path ? "its path" : g.sun_path);
        closesocket(s); closesocket(c); DeleteFileA(q.c_str());
        SOCKET own = listenOn(q, 5); c = socket(AF_UNIX, SOCK_STREAM, 0); br = bind(c, (sockaddr *)&a, sizeof a);
        printf("  bound to a path where its own listener is: %d error %d\n", br, br ? WSAGetLastError() : 0);
        closesocket(c); closesocket(own); DeleteFileA(q.c_str()); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 9. a connection kept: what non-blocking sends take while nobody reads\n");
    int units[] = {100, 8192, 65536, 1048576, 16777216};
    for (int acc = 0; acc < 2; acc++) for (int sb = 0; sb < 2; sb++) for (int n : units) {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN), c = dial(p); SOCKET a = acc ? accept(l, 0, 0) : INVALID_SOCKET; nonblock(c, true);
        int def = 0, dl = sizeof def; getsockopt(c, SOL_SOCKET, SO_SNDBUF, (char *)&def, &dl);
        int big = 1 << 20, sr = sb ? setsockopt(c, SOL_SOCKET, SO_SNDBUF, (char *)&big, sizeof big) : 0;
        std::vector<char> b(n, 'x'); long long total = 0; int whole = 0, partial = 0, e = 0;
        while (total < (64LL << 20)) { int r = send(c, b.data(), n, 0); if (r < 0) { e = WSAGetLastError(); break; } total += r; if (r == n) whole++; else { partial = r; } }
        printf("  %s, SO_SNDBUF %s (%d): units of %8d: %d whole, last partial %d, %lld bytes, error %d\n", acc ? "accepted" : "waiting ", sb ? (sr ? "refused" : "1 MiB  ") : "default", def, n, whole, partial, total, e);
        closesocket(c); if (a != INVALID_SOCKET) closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 10. other ends: no file, a file whose listener is closed, a listener closed with one waiting\n");
    {
        int e; dial(newPath(), &e); printf("  no file: %d\n", e);
        std::string p = newPath(); SOCKET l = listenOn(p, 5); SOCKET c = dial(p); send(c, "abcd", 4, 0); closesocket(l);
        char x[4]; int r = readable(c, 1000) ? recv(c, x, 4, 0) : -2; printf("  listener closed, one waiting: recv %d error %d\n", r, r < 0 ? WSAGetLastError() : 0);
        dial(p, &e); printf("  a closed listener's file: %d\n", e); closesocket(c); DeleteFileA(p.c_str());
    }

    printf("== 11. the sender's process ends before the accept: what arrives, by how it ended\n");
    const char *ways[] = {"leave", "cleanup", "shutdown", "close", "shutdown+close", "close+kill", "kill"};
    for (int n : {100, 100000, 4000000}) for (const char *how : ways) {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); DWORD code = 9;
        PROCESS_INFORMATION pi = child(argv[0], "send \"" + p + "\" " + std::to_string(n) + " " + how); WaitForSingleObject(pi.hProcess, 20000); GetExitCodeProcess(pi.hProcess, &code); CloseHandle(pi.hProcess); CloseHandle(pi.hThread);
        SOCKET a = accept(l, 0, 0); int e, de; ULONG pid = peerPid(a, &e); long long got = drain(a, &de);
        printf("  %7d bytes, %-14s: arrived %lld, end %d, pid %s (exit %lu)\n", n, how, got, de, pid == pi.dwProcessId ? "right" : "WRONG", code);
        closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }
    printf("== 12. the same, but accepted before the process ends (a connection kept)\n");
    for (const char *how : ways) {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); PROCESS_INFORMATION pi = child(argv[0], "send \"" + p + "\" 100000 " + how);
        SOCKET a = accept(l, 0, 0); WaitForSingleObject(pi.hProcess, 20000); CloseHandle(pi.hProcess); CloseHandle(pi.hThread);
        int de; long long got = drain(a, &de); printf("  %-14s: arrived %lld, end %d\n", how, got, de); closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 13. whose listener is at a path: the process id seen by who connects, and its cost\n");
    {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN); int e, N = 500, right = 0; Clock::time_point t = Clock::now();
        for (int i = 0; i < N; i++) { SOCKET c = dial(p); right += peerPid(c, &e) == GetCurrentProcessId(); closesocket(c); }
        printf("  before any accept: right %d of %d, error %d, %.1f us each; each leaves an empty connection there\n", right, N, e, since(t) / N * 1e6);
        closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 14. four threads that send 100000 bytes at once on one connection: are the pieces mixed?\n");
    {
        std::string p = newPath(); SOCKET l = listenOn(p, SOMAXCONN), c = dial(p), a = accept(l, 0, 0); nonblock(c, true); std::vector<std::thread> v; std::atomic<int> partial{0};
        for (int k = 0; k < 4; k++) v.emplace_back([&, k] { std::vector<char> b(100000, (char)('a' + k)); for (int i = 0; i < 500; i++) { for (;;) { int r = send(c, b.data(), 100000, 0); if (r == 100000) break; if (r > 0) { partial++; break; } Sleep(0); } } });
        std::vector<char> b(100000); int mixed = 0; for (int i = 0; i < 2000; i++) { if (!readAll(a, b.data(), 100000)) { printf("  ended early\n"); break; } for (char x : b) if (x != b[0]) { mixed++; break; } }
        for (auto &t : v) t.join(); printf("  2000 pieces: %d mixed, %d partial sends\n", mixed, partial.load());
        closesocket(c); closesocket(a); closesocket(l); DeleteFileA(p.c_str());
    }

    printf("== 15. eight senders, a queue of 5, a connection each: each sender's order, and the refusals\n");
    {
        std::string p = newPath(); SOCKET l = listenOn(p, 1); std::vector<std::thread> v; std::atomic<int> refused{0}, other{0}; Clock::time_point t = Clock::now();
        for (int k = 0; k < 8; k++) v.emplace_back([&, k] { for (int i = 0; i < 1000; i++) { int m[2] = {k, i}, e; SOCKET c; while ((c = dial(p, &e)) == INVALID_SOCKET) { if (e == WSAENOBUFS) refused++; else other++; Sleep(1); } send(c, (char *)m, 8, 0); closesocket(c); } });
        int next[8] = {0}, bad = 0; for (int i = 0; i < 8000; i++) { SOCKET a = accept(l, 0, 0); int m[2] = {0, -1}; if (!readAll(a, (char *)m, 8) || m[1] != next[m[0]]) bad++; else next[m[0]]++; closesocket(a); }
        for (auto &x : v) x.join(); printf("  8000 datagrams, %d wrong, refused %d (10055), other errors %d, %.2f s\n", bad, refused.load(), other.load(), since(t));
        closesocket(l); DeleteFileA(p.c_str());
    }
    return 0;
}
