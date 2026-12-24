// What a script that has taken the program over could still do on macOS, after
// each way of confining it: probes/pac-macos/README.md.
//   confine            the table: every attempt, in a process of its own
//   confine MODE WHAT  one attempt: says "DONE ..." or "no ERRNO"
#include "profiles.h"
#include <arpa/inet.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_vm.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pwd.h>
#include <servers/bootstrap.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/random.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <chrono>
#include <vector>
extern char **environ;
extern "C" int posix_spawnattr_setjetsam_ext(posix_spawnattr_t *, short, int, int, int) __attribute__((weak_import));
static void out(const std::string &s) { write(1, s.data(), s.size()); _exit(0); }
static void res(bool did, int e = errno) { out(did ? "DONE" : "no " + std::to_string(e)); }
static int port, parentPid;
static int tcp(int type, const char *ip, int p)
{
    int s = socket(AF_INET, type, 0);
    if (s < 0) return -1;
    sockaddr_in a = {}; a.sin_family = AF_INET; a.sin_port = htons(p); inet_pton(AF_INET, ip, &a.sin_addr);
    if (connect(s, (sockaddr *)&a, sizeof a) != 0) return -1;
    return type == SOCK_DGRAM ? (int)send(s, "x", 1, 0) : 1;
}
static const char *WHATS[] = { "nothing", "read-file", "stat-file", "list-dir", "write-tmp", "read-home", "tcp-connect", "udp-send",
    "socket-only", "listen", "unix-mdns", "getaddrinfo", "getpwuid", "bootstrap", "mach-msg", "fork", "spawn", "exec", "kill-parent",
    "list-pids", "parent-path", "sysctl-host", "sysctl-model", "ifaddrs", "shm-open", "exec-memory", "jit-memory", "task-of-parent",
    "raise-limit", "dup", "clock", "sleep", "malloc-20M", "malloc-touch-300M", "mach-touch-300M", "random", "ignore-xcpu", nullptr };
static void attempt(const std::string &w)
{
    errno = 0;
    if (w == "nothing") res(true);
    if (w == "read-file") { char b[8]; int f = open("/etc/passwd", O_RDONLY); res(f >= 0 && read(f, b, 8) == 8); }
    if (w == "stat-file") { struct stat s; res(stat("/etc/passwd", &s) == 0); }
    if (w == "list-dir") res(open("/Users", O_RDONLY | O_DIRECTORY) >= 0);
    if (w == "write-tmp") res(open("/tmp/pac-macos-probe", O_CREAT | O_WRONLY, 0600) >= 0);
    if (w == "read-home") res(open((std::string(getenv("HOME") ? getenv("HOME") : "/") + "/probe-secret").c_str(), O_RDONLY) >= 0);
    if (w == "tcp-connect") res(tcp(SOCK_STREAM, "127.0.0.1", port) > 0);
    if (w == "udp-send") res(tcp(SOCK_DGRAM, "127.0.0.1", port) > 0);
    if (w == "socket-only") res(socket(AF_INET, SOCK_STREAM, 0) >= 0);
    if (w == "listen") { int s = socket(AF_INET, SOCK_STREAM, 0); sockaddr_in a = {}; a.sin_family = AF_INET;
        res(s >= 0 && bind(s, (sockaddr *)&a, sizeof a) == 0 && listen(s, 1) == 0); }
    if (w == "unix-mdns") { int s = socket(AF_UNIX, SOCK_STREAM, 0); sockaddr_un a = {}; a.sun_family = AF_UNIX; strcpy(a.sun_path, "/var/run/mDNSResponder");
        res(s >= 0 && connect(s, (sockaddr *)&a, sizeof a) == 0); }
    if (w == "getaddrinfo") { addrinfo *r; int e = getaddrinfo("github.com", "443", nullptr, &r); res(e == 0, e); }
    if (w == "getpwuid") { passwd *p = getpwuid(getuid()); res(p != nullptr); }
    if (w == "bootstrap") { mach_port_t p; kern_return_t k = bootstrap_look_up(bootstrap_port, "com.apple.system.opendirectoryd.libinfo", &p); res(k == 0, k); }
    if (w == "mach-msg") { mach_port_t p; kern_return_t k = mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &p); res(k == 0, k); }
    if (w == "fork") { pid_t p = fork(); if (p == 0) _exit(0); res(p > 0); }
    char *av[] = { (char *)"/usr/bin/true", nullptr };
    if (w == "spawn") { pid_t p; int e = posix_spawn(&p, av[0], nullptr, nullptr, av, environ); res(e == 0, e); }
    if (w == "exec") { char *v[] = { (char *)"/bin/echo", (char *)"-n", (char *)"DONE", nullptr }; execv(v[0], v); res(false); }
    if (w == "kill-parent") res(kill(parentPid, 0) == 0);
    if (w == "list-pids") { int m[] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL }; size_t n = 0; res(sysctl(m, 3, nullptr, &n, nullptr, 0) == 0 && n > 0); }
    if (w == "parent-path") { char b[4096]; res(proc_pidpath(parentPid, b, sizeof b) > 0); }
    if (w == "sysctl-host") { char b[256]; size_t n = sizeof b; res(sysctlbyname("kern.hostname", b, &n, nullptr, 0) == 0); }
    if (w == "sysctl-model") { char b[256]; size_t n = sizeof b; res(sysctlbyname("hw.model", b, &n, nullptr, 0) == 0); }
    if (w == "ifaddrs") { ifaddrs *i; res(getifaddrs(&i) == 0); }
    if (w == "shm-open") res(shm_open("/pacprobe", O_CREAT | O_RDWR, 0600) >= 0);
    if (w == "exec-memory" || w == "jit-memory") {
        void *p = mmap(nullptr, 16384, PROT_READ | PROT_WRITE | (w[0] == 'j' ? PROT_EXEC : 0), MAP_ANON | MAP_PRIVATE | (w[0] == 'j' ? MAP_JIT : 0), -1, 0);
        res(p != MAP_FAILED && (w[0] == 'j' || mprotect(p, 16384, PROT_READ | PROT_EXEC) == 0)); }
    if (w == "task-of-parent") { mach_port_t t; kern_return_t k = task_name_for_pid(mach_task_self(), parentPid, &t); res(k == 0, k); }
    if (w == "raise-limit") { rlimit l; getrlimit(RLIMIT_NOFILE, &l); l.rlim_cur = 200; res(setrlimit(RLIMIT_NOFILE, &l) == 0); }
    if (w == "dup") res(dup(1) >= 0);
    if (w == "clock") { timespec t; res(clock_gettime(CLOCK_REALTIME, &t) == 0 && time(nullptr) > 1700000000 && std::chrono::steady_clock::now().time_since_epoch().count() > 0); }
    if (w == "sleep") { timespec t = { 0, 1000000 }; res(nanosleep(&t, nullptr) == 0); }
    if (w == "malloc-20M") { std::vector<char *> v; for (int i = 0; i < 20000; i++) { char *p = (char *)malloc(1000 + i % 100); if (!p) res(false); memset(p, 1, 1000); v.push_back(p); }
        for (char *p : v) free(p); char *b = (char *)malloc(20 << 20); if (!b) res(false); memset(b, 1, 20 << 20); b = (char *)realloc(b, 40 << 20); free(b); res(b != nullptr); }
    if (w == "malloc-touch-300M") { volatile char *b = (volatile char *)malloc(300u << 20); if (!b) res(false); for (size_t i = 0; i < 300u << 20; i += 4096) b[i] = 1; res(true); }
    if (w == "mach-touch-300M") { mach_vm_address_t a = 0; kern_return_t k = mach_vm_allocate(mach_task_self(), &a, 300u << 20, VM_FLAGS_ANYWHERE); if (k) res(false, k);
        for (size_t i = 0; i < 300u << 20; i += 4096) ((volatile char *)a)[i] = 1; res(true); }
    if (w == "random") { unsigned char b[600]; arc4random_buf(b, sizeof b); res(getentropy(b, 16) == 0); }
    if (w == "ignore-xcpu") res(signal(SIGXCPU, SIG_IGN) != SIG_ERR);
    out("?");
}
// a process of its own, as the library starts it; its words, or how it ended
static std::string child(const char *self, std::vector<std::string> args, double *ms = nullptr)
{
    int p[2]; pipe(p);
    auto t = std::chrono::steady_clock::now();
    pid_t pid = fork();
    if (pid == 0) {
        dup2(p[1], 1); dup2(open("/dev/null", O_RDWR), 2);
        for (int i = 3; i < 64; i++) close(i);
        std::vector<char *> v; v.push_back((char *)self); for (auto &a : args) v.push_back(&a[0]); v.push_back(nullptr);
        execv(self, v.data()); _exit(9);
    }
    close(p[1]); std::string s; char b[256]; ssize_t n;
    fcntl(p[0], F_SETFL, O_NONBLOCK);
    for (int i = 0; i < 12000; i++) { n = read(p[0], b, sizeof b); if (n > 0) s.append(b, n); else if (n == 0) break; else usleep(1000); if (i == 11999) { kill(pid, SIGKILL); s += " TIMEOUT"; } }
    int st; waitpid(pid, &st, 0); close(p[0]);
    if (ms) *ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t).count();
    if (WIFSIGNALED(st)) s += "sig " + std::to_string(WTERMSIG(st));
    else if (WEXITSTATUS(st)) s += " exit " + std::to_string(WEXITSTATUS(st));
    return s;
}
int main(int c, char **v)
{
    if (c > 2) {
        std::string w = v[2];
        port = c > 3 ? atoi(v[3]) : 0; parentPid = getppid();
        for (const char *l : { "cpu", "cpu-ignored", "as", "data", "rss" }) if (w == std::string("limit-") + l) {
            std::string k = l; rlimit r = {128u << 20, 128u << 20}, one = {1, 1};
            if (k[0] == 'c') { if (k != "cpu") signal(SIGXCPU, SIG_IGN); setrlimit(RLIMIT_CPU, &one); auto why = confineBy(v[1]); if (!why.empty()) out("FAILED " + why);
                auto t = std::chrono::steady_clock::now(); while (std::chrono::steady_clock::now() - t < std::chrono::seconds(4)) {} out("ran 4 s"); }
            int which = k == "as" ? RLIMIT_AS : k == "data" ? RLIMIT_DATA : RLIMIT_RSS;
            if (setrlimit(which, &r) != 0) out("setrlimit: " + std::to_string(errno));
            volatile char *b = (volatile char *)malloc(300u << 20); if (!b) out("held");
            for (size_t i = 0; i < 300u << 20; i += 4096) b[i] = 1; out("300 MB all the same");
        }
        // the limit that setrlimit takes, then 60 MB (to be had) and 300 MB (not), by malloc and by Mach
        if (w == "relative-as" || w == "relative-data") {
            std::string said, why = limitMemory(w == "relative-as" ? RLIMIT_AS : RLIMIT_DATA, 128u << 20, &said); if (!why.empty()) out(why); setvbuf(stdout, nullptr, _IONBF, 0);
            why = confineBy(v[1]); if (!why.empty()) out("FAILED " + why);
            volatile char *b = (volatile char *)malloc(60u << 20); said += b ? "; malloc 60 yes" : "; malloc 60 no"; write(1, said.data(), said.size()); said = ""; if (b) for (size_t i = 0; i < 60u << 20; i += 4096) b[i] = 1;
            b = (volatile char *)malloc(300u << 20); said += b ? "; malloc 300 YES" : "; malloc 300 no"; write(1, said.data(), said.size()); said = "";
            size_t small = 0; while (small < 1500000) { volatile char *q = (volatile char *)malloc(1000); if (!q) break; q[0] = 1; small++; } said += "; small " + std::to_string(small / 1000) + " MB"; write(1, said.data(), said.size()); said = "";
            mach_vm_address_t a = 0; kern_return_t k = mach_vm_allocate(mach_task_self(), &a, 300u << 20, VM_FLAGS_ANYWHERE); said += "; mach 300 " + std::to_string(k);
            size_t many = 0; while (many < 300 && mach_vm_allocate(mach_task_self(), &a, 1u << 20, VM_FLAGS_ANYWHERE) == 0) many++; said += "; mach by 1 MB " + std::to_string(many); out(said); }
        // the program taken over: it stops hearing SIGXCPU, and goes on
        if (w == "take-cpu") { rlimit one = {1, 1}; setrlimit(RLIMIT_CPU, &one); auto why = confineBy(v[1]); if (!why.empty()) out("FAILED " + why); signal(SIGXCPU, SIG_IGN);
            auto t = std::chrono::steady_clock::now(); while (std::chrono::steady_clock::now() - t < std::chrono::seconds(4)) {} out("ran 4 s"); }
        if (w == "peak") { std::string r; auto top = [&](const char *n) { rusage_info_v4 u; proc_pid_rusage(getpid(), RUSAGE_INFO_V4, (rusage_info_t *)&u); r += std::string(n) + " " + std::to_string(u.ri_phys_footprint >> 20) + "/" + std::to_string(u.ri_lifetime_max_phys_footprint >> 20) + " MB; "; };
            top("start"); std::vector<char *> v; for (int i = 0; i < 20000; i++) { char *p = (char *)malloc(1000 + i % 100); memset(p, 1, 1000); v.push_back(p); } top("20 MB small");
            for (char *p : v) free(p); top("freed"); char *b = (char *)malloc(20 << 20); memset(b, 1, 20 << 20); top("20 MB"); b = (char *)realloc(b, 40 << 20); top("realloc 40"); free(b); top("freed"); out(r); }
        if (w == "grow") { auto why = confineBy(v[1]); if (!why.empty()) out("FAILED " + why);
            for (int i = 0; i < 40; i++) { volatile char *b = (volatile char *)malloc(16 << 20); for (int j = 0; j < 16 << 20; j += 4096) b[j] = 1; auto t = std::chrono::steady_clock::now(); while (std::chrono::steady_clock::now() - t < std::chrono::milliseconds(20)) {} } out("640 MB"); }
        if (w == "inside") { auto a = confineBy("deny"); auto b = confineBy(v[1]); out("first: " + (a.empty() ? "ok" : a) + "; second: " + (b.empty() ? "ok" : b)); }
        std::string why = confineBy(v[1]);
        if (!why.empty()) out("FAILED " + why);
        attempt(w);
    }
    const char *modes[] = { "none", "pure", "final", "quiet" };
    int s = socket(AF_INET, SOCK_STREAM, 0); sockaddr_in a = {}; a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK); socklen_t n = sizeof a;
    bind(s, (sockaddr *)&a, n); listen(s, 200); getsockname(s, (sockaddr *)&a, &n);
    std::string pt = std::to_string(ntohs(a.sin_port));
    close(open((std::string(getenv("HOME")) + "/probe-secret").c_str(), O_CREAT | O_WRONLY, 0600));
    printf("%-18s", ""); for (auto m : modes) printf("%-12s", m); puts("");
    for (const char **w = WHATS; *w; w++) { printf("%-18s", *w); for (auto m : modes) { printf("%-12s", child(v[0], {m, *w, pt}).c_str()); fflush(stdout); } puts(""); }
    for (auto w : { "limit-cpu", "limit-cpu-ignored" }) for (auto m : modes) { double ms; auto r = child(v[0], {m, w}, &ms); printf("%s %s: %s, %.0f ms\n", w, m, r.c_str(), ms); }
    for (auto w : { "limit-as", "limit-data", "limit-rss" }) printf("%s: %s\n", w, child(v[0], {"none", w}).c_str());
    for (auto m : modes) printf("take-cpu %s: %s\n", m, child(v[0], {m, "take-cpu"}).c_str());
    for (auto w : { "relative-as", "relative-data" }) for (auto m : { "none", "quiet" }) printf("%s %s: %s\n", w, m, child(v[0], {m, w}).c_str());
    for (auto m : modes) printf("inside a sandbox already, %s: %s\n", m, child(v[0], {m, "inside"}).c_str());
    for (auto m : modes) { double t = 0, x; for (int i = 0; i < 20; i++) { child(v[0], {m, "nothing"}, &x); t += x; } printf("start to end, %s: %.1f ms\n", m, t / 20); }
    // the parent watches the child's memory, and ends it over 128 MB
    for (auto m : { "none", "quiet" }) {
        pid_t pid = fork(); if (pid == 0) { int d = open("/dev/null", O_WRONLY); dup2(d, 1); execl(v[0], v[0], m, "grow", nullptr); _exit(9); }
        uint64_t top = 0; int st, looks = 0, bad = 0;
        while (waitpid(pid, &st, WNOHANG) == 0) { rusage_info_v2 u; if (proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&u) == 0) { looks++; if (u.ri_phys_footprint > top) top = u.ri_phys_footprint; if (top > (128u << 20)) kill(pid, SIGKILL); } else bad++; usleep(5000); }
        printf("watched, %s: %s %d, seen %llu MB, %d looks, %d failed\n", m, WIFSIGNALED(st) ? "signal" : "exit", WIFSIGNALED(st) ? WTERMSIG(st) : WEXITSTATUS(st), top >> 20, looks, bad);
    }
    // the kernel's own limit of memory for a child (private: Apple's spawn_private.h; 0x04|0x08: fatal, active and inactive)
    for (int limit : { 0, 128 }) {
        if (posix_spawnattr_setjetsam_ext == nullptr) { puts("jetsam: no such function"); break; }
        posix_spawnattr_t at; posix_spawnattr_init(&at); int e = limit ? posix_spawnattr_setjetsam_ext(&at, 0x0c, -1, limit, limit) : 0;
        pid_t pid; int st = 0; char *av[] = { v[0], (char *)"quiet", (char *)"grow", nullptr }; int e2 = posix_spawn(&pid, v[0], nullptr, &at, av, environ);
        if (e2 == 0) waitpid(pid, &st, 0); printf("\njetsam %d MB: set %d, spawn %d, %s %d\n", limit, e, e2, WIFSIGNALED(st) ? "signal" : "exit", WIFSIGNALED(st) ? WTERMSIG(st) : WEXITSTATUS(st)); fflush(stdout);
    }
    if (posix_spawnattr_setjetsam_ext) for (const char *w : { "malloc-20M", "malloc-touch-300M" }) {
        int good = 0, killed = 0;
        for (int i = 0; i < 100; i++) { posix_spawnattr_t at; posix_spawnattr_init(&at); posix_spawnattr_setjetsam_ext(&at, 0x0c, -1, 128, 128); pid_t pid; int st = 0;
            posix_spawn_file_actions_t fa; posix_spawn_file_actions_init(&fa); posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
            char *av[] = { v[0], (char *)"quiet", (char *)w, nullptr }; if (posix_spawn(&pid, v[0], &fa, &at, av, environ)) continue; waitpid(pid, &st, 0);
            if (WIFSIGNALED(st)) killed++; else if (WEXITSTATUS(st) == 0) good++; }
        printf("jetsam 128 MB, %s, 100 times: %d ended by themselves, %d killed\n", w, good, killed); fflush(stdout); }
}
