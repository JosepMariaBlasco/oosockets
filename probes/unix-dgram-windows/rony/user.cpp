// Rony's check of R6: with a connection for each datagram, does the receiver still learn the USER of a
// sender whose process has ended, and can a connected socket tell its partner from an impostor?
// cl /EHsc /O2 user.cpp ws2_32.lib advapi32.lib
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <sddl.h>
#include <stdio.h>
#include <string.h>
#include <string>
#include <vector>
#ifndef SIO_AF_UNIX_GETPEERPID
#define SIO_AF_UNIX_GETPEERPID _WSAIOR(IOC_VENDOR, 256)
#endif
struct UnixAddr { ADDRESS_FAMILY sun_family; char sun_path[108]; };
static std::string dir; static int counter = 0;
static std::string newPath() { return dir + "r6u-" + std::to_string(GetCurrentProcessId()) + "-" + std::to_string(++counter) + ".sock"; }
static UnixAddr addr(const std::string &p) { UnixAddr a; memset(&a, 0, sizeof a); a.sun_family = AF_UNIX; strncpy(a.sun_path, p.c_str(), 107); return a; }
static SOCKET listenOn(const std::string &p) { SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0); UnixAddr a = addr(p); if (bind(s, (sockaddr *)&a, sizeof a) || listen(s, SOMAXCONN)) { printf("listen %d\n", WSAGetLastError()); exit(1); } return s; }
static SOCKET dial(const std::string &p) { SOCKET s = socket(AF_UNIX, SOCK_STREAM, 0); UnixAddr a = addr(p); if (connect(s, (sockaddr *)&a, sizeof a)) { closesocket(s); return INVALID_SOCKET; } return s; }
static ULONG peerPid(SOCKET s) { ULONG pid = 0; DWORD n = 0; WSAIoctl(s, SIO_AF_UNIX_GETPEERPID, 0, 0, &pid, sizeof pid, &n, 0, 0); return pid; }
static PROCESS_INFORMATION run(const std::string &args) { char exe[MAX_PATH]; GetModuleFileNameA(0, exe, MAX_PATH); std::string c = std::string("\"") + exe + "\" " + args; STARTUPINFOA si; memset(&si, 0, sizeof si); si.cb = sizeof si; PROCESS_INFORMATION pi; memset(&pi, 0, sizeof pi); if (!CreateProcessA(0, &c[0], 0, 0, FALSE, 0, 0, 0, &si, &pi)) printf("CreateProcess %lu\n", GetLastError()); return pi; }
static std::string userOf(DWORD pid)
{
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid); if (!h) return "no process (" + std::to_string(GetLastError()) + ")";
    HANDLE t; if (!OpenProcessToken(h, TOKEN_QUERY, &t)) { std::string r = "no token (" + std::to_string(GetLastError()) + ")"; CloseHandle(h); return r; }
    std::vector<char> b(512); DWORD n; std::string r = "?"; if (GetTokenInformation(t, TokenUser, b.data(), 512, &n)) { char *x; if (ConvertSidToStringSidA(((TOKEN_USER *)b.data())->User.Sid, &x)) { r = x; LocalFree(x); } }
    DWORD code = 0; GetExitCodeProcess(h, &code); r += code == STILL_ACTIVE ? " (running)" : " (ended)"; CloseHandle(t); CloseHandle(h); return r;
}
int main(int argc, char **argv)
{
    setvbuf(stdout, 0, _IONBF, 0); WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
    if (argc > 1 && !strcmp(argv[1], "nothing")) return 0;
    if (argc > 1 && !strcmp(argv[1], "send")) { SOCKET s = dial(argv[2]); send(s, "abcd", 4, 0); closesocket(s); return 0; }
    if (argc > 1 && !strcmp(argv[1], "listener")) { SOCKET s = dial(argv[2]); bool right = peerPid(s) == (ULONG)atoi(argv[3]); closesocket(s); return right ? 0 : 1; }
    if (argc > 1 && !strcmp(argv[1], "listen")) {     // listen PATH: what arrives, for the other languages
        SOCKET l = listenOn(argv[2]); for (;;) { SOCKET a = accept(l, 0, 0); char b[200]; int n = 0, r; while (n < 199 && (r = recv(a, b + n, 199 - n, 0)) > 0) n += r; ULONG p = peerPid(a); closesocket(a); b[n] = 0;
          printf("  %d bytes from process %lu:", n, p); for (int i = 0; i < n; i++) printf(b[i] >= 32 && b[i] < 127 ? "%c" : "\\x%02x", (unsigned char)b[i]); printf("\n"); if (strstr(b, "END")) return 0; } }
    char tmp[MAX_PATH + 1]; dir.assign(tmp, GetTempPathA(sizeof tmp, tmp));
    printf("me: %s\n== the sender has sent, closed and ended before the accept\n", userOf(GetCurrentProcessId()).c_str());
    for (int more : {0, 3000}) {
        std::string p = newPath(); SOCKET l = listenOn(p); PROCESS_INFORMATION pi = run("send \"" + p + "\""); WaitForSingleObject(pi.hProcess, 20000); CloseHandle(pi.hProcess); CloseHandle(pi.hThread); Sleep(200);
        printf("  before the accept, process %lu: %s\n", pi.dwProcessId, userOf(pi.dwProcessId).c_str());
        int again = 0; for (int i = 0; i < more; i++) { PROCESS_INFORMATION q = run("nothing"); if (q.dwProcessId == pi.dwProcessId) again++; WaitForSingleObject(q.hProcess, 20000); CloseHandle(q.hProcess); CloseHandle(q.hThread); }
        if (more) printf("  %d other processes started meanwhile: its id was given to %d of them\n", more, again);
        SOCKET a = accept(l, 0, 0); ULONG id = peerPid(a); printf("  accepted: process id %s, %s\n", id == pi.dwProcessId ? "right" : "WRONG", userOf(id).c_str());
        closesocket(a); Sleep(200); printf("  after our end is closed: %s\n", userOf(id).c_str()); closesocket(l); DeleteFileA(p.c_str());
    }
    printf("== who connects to a path learns whose listener is there\n");
    { std::string p = newPath(); SOCKET l = listenOn(p); PROCESS_INFORMATION pi = run("listener \"" + p + "\" " + std::to_string(GetCurrentProcessId())); WaitForSingleObject(pi.hProcess, 20000); DWORD c; GetExitCodeProcess(pi.hProcess, &c);
      SOCKET a = accept(l, 0, 0); char x; int r = recv(a, &x, 1, 0); printf("  in another process: %s; at the listener an empty connection (recv %d) from process %s\n", c == 0 ? "right" : "WRONG", r, peerPid(a) == pi.dwProcessId ? "right" : "WRONG"); closesocket(l); DeleteFileA(p.c_str()); }
    printf("== cost of asking for the user at each datagram\n");
    { LARGE_INTEGER f, t0, t1; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&t0); for (int i = 0; i < 5000; i++) userOf(GetCurrentProcessId()); QueryPerformanceCounter(&t1); printf("  %.1f us (the SID, without its name)\n", (t1.QuadPart - t0.QuadPart) * 1e6 / f.QuadPart / 5000); }
    return 0;
}
