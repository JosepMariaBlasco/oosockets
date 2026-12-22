/* The helper process: the engine and PAC's functions; stdin and stdout only.
   In:  "<len> <len>\n" script, call.  Asks "D name\n", hears "addr\n" or "\n".  Ends "R text\n" or "E text\n". */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <errno.h>
#include <signal.h>
#include <sys/types.h>
#include <sys/time.h>
#include <sys/resource.h>
#include "quickjs.h"
#include "lib.h"
#if defined(__linux__)
#include <stddef.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <sys/mman.h>
#include <linux/seccomp.h>
#include <linux/filter.h>
#include <linux/audit.h>
/* The numbers of the calls are this architecture's alone: from x86_64, int $0x80 makes i386's, where 15 is
   chmod and not rt_sigreturn (Rony, 22/12/2026). One that is not here does not build: no filter without it. */
#if defined(__x86_64__)
#define OUR_ARCH AUDIT_ARCH_X86_64
#elif defined(__i386__)
#define OUR_ARCH AUDIT_ARCH_I386
#elif defined(__aarch64__) && defined(__AARCH64EL__)
#define OUR_ARCH AUDIT_ARCH_AARCH64
#elif defined(__arm__) && defined(__ARMEL__)
#define OUR_ARCH AUDIT_ARCH_ARM
#elif defined(__powerpc64__) && defined(__LITTLE_ENDIAN__)
#define OUR_ARCH AUDIT_ARCH_PPC64LE
#elif defined(__s390x__)
#define OUR_ARCH AUDIT_ARCH_S390X
#elif defined(__riscv) && __riscv_xlen == 64
#define OUR_ARCH AUDIT_ARCH_RISCV64
#else
#error "seccomp: which AUDIT_ARCH is this?"
#endif
#elif defined(__FreeBSD__)
#include <sys/capsicum.h>
#elif defined(__sun)
#include <priv.h>
#endif
static const char *sandbox(void)
{
    struct rlimit z = {0, 0}, cpu = {30, 30}, mem = {128u << 20, 128u << 20};
    /* the engine's own limit (32 MB) holds only while the engine is sound */
    setrlimit(RLIMIT_DATA, &mem);
#if defined(RLIMIT_AS) && !defined(__NetBSD__)      /* there, 128 MB of addresses are not enough to start with */
    setrlimit(RLIMIT_AS, &mem);
#endif
    setrlimit(RLIMIT_CORE, &z); setrlimit(RLIMIT_FSIZE, &z); setrlimit(RLIMIT_CPU, &cpu);
#ifdef RLIMIT_NPROC
    setrlimit(RLIMIT_NPROC, &z);
#endif
#if defined(__OpenBSD__)
    return pledge("stdio", NULL) ? "pledge failed" : "pledge";
#elif defined(__FreeBSD__)
    return cap_enter() ? "capsicum failed" : "capsicum";
#elif defined(__linux__)
#define OK(n) BPF_JUMP(BPF_JMP|BPF_JEQ|BPF_K, n, 0, 1), BPF_STMT(BPF_RET|BPF_K, SECCOMP_RET_ALLOW)
    struct sock_filter f[] = {
        BPF_STMT(BPF_LD|BPF_W|BPF_ABS, offsetof(struct seccomp_data, arch)),
        BPF_JUMP(BPF_JMP|BPF_JEQ|BPF_K, OUR_ARCH, 1, 0),
        BPF_STMT(BPF_RET|BPF_K, SECCOMP_RET_KILL_PROCESS),
        BPF_STMT(BPF_LD|BPF_W|BPF_ABS, offsetof(struct seccomp_data, nr)),
#if defined(__x86_64__)
        BPF_JUMP(BPF_JMP|BPF_JGE|BPF_K, 0x40000000, 0, 1),      /* x32's */
        BPF_STMT(BPF_RET|BPF_K, SECCOMP_RET_KILL_PROCESS),
#endif
        OK(__NR_read), OK(__NR_write), OK(__NR_brk), OK(__NR_munmap), OK(__NR_mremap),
#ifdef __NR_mmap
        OK(__NR_mmap),
#endif
#ifdef __NR_mmap2
        OK(__NR_mmap2),
#endif
#ifdef __NR_clock_gettime64
        OK(__NR_clock_gettime64),
#endif
#ifdef __NR_futex_time64
        OK(__NR_futex_time64),
#endif
        OK(__NR_clock_gettime), OK(__NR_gettimeofday), OK(__NR_futex), OK(__NR_exit), OK(__NR_exit_group),
        OK(__NR_rt_sigreturn), OK(__NR_madvise),
        BPF_STMT(BPF_RET|BPF_K, SECCOMP_RET_KILL_PROCESS) };
    struct sock_fprog p = { sizeof f / sizeof *f, f };
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) || prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &p)) return "seccomp failed";
    return "seccomp";
#elif defined(__sun)
    /* no privilege left, not even the basic ones: no file, no socket, no fork, no exec */
    priv_set_t *none = priv_allocset(); if (!none) return "privileges failed";
    priv_emptyset(none);
    return setppriv(PRIV_SET, PRIV_PERMITTED, none) || setppriv(PRIV_SET, PRIV_LIMIT, none) ? "privileges failed" : "privileges";
#else
    { struct rlimit nf = {3, 3}; setrlimit(RLIMIT_NOFILE, &nf); }
    return "limits only";
#endif
}
static void put(const char *s, size_t n) { while (n) { ssize_t r = write(1, s, n); if (r <= 0) _exit(3); s += r; n -= (size_t)r; } }
static void say(char k, const char *t) { char b[8192]; int n = snprintf(b, sizeof b, "%c %.8000s", k, t); for (int i = 0; i < n; i++) if (b[i] == '\n' || b[i] == '\r') b[i] = ' '; b[n++] = '\n'; put(b, (size_t)n); }
static size_t line(char *b, size_t max) { size_t n = 0; char c; while (read(0, &c, 1) == 1) { if (c == '\n') { b[n] = 0; return n; } if (n + 1 < max) b[n++] = c; } _exit(3); }
static JSValue ask(JSContext *c, JSValueConst t, int n, JSValueConst *a, int magic)
{
    char b[256] = ""; const char *h = magic == 'D' ? JS_ToCString(c, a[0]) : NULL;
    if (magic == 'D' && !h) return JS_EXCEPTION;
    say((char)magic, h ? h : ""); if (h) JS_FreeCString(c, h);
    return line(b, sizeof b) ? JS_NewString(c, b) : JS_NULL;
}
static void run(JSContext *c, const char *s, size_t n, const char *f, int last)
{
    JSValue v = JS_Eval(c, s, n, f, JS_EVAL_TYPE_GLOBAL); int e = JS_IsException(v);
    if (e || last) { JSValue x = e ? JS_GetException(c) : v; const char *p = JS_ToCString(c, x); say(e ? 'E' : 'R', p ? p : "?"); _exit(e); }
    JS_FreeValue(c, v);
}
int main(int argc, char **argv)
{
    char b[64]; size_t n = 0, m = 0; time_t now = time(NULL); tzset(); localtime(&now);
    signal(SIGPIPE, SIG_IGN);
    line(b, sizeof b); if (sscanf(b, "%zu %zu", &n, &m) != 2 || n > (4u << 20) || m > 65536) return 2;
    char *s = malloc(n + 1), *q = malloc(m + 1); size_t h = 0; ssize_t r;
    while (h < n && (r = read(0, s + h, n - h)) > 0) h += (size_t)r;
    s[n] = 0; h = 0;
    while (h < m && (r = read(0, q + h, m - h)) > 0) h += (size_t)r;
    q[m] = 0;
    JSRuntime *rt = JS_NewRuntime(); JS_SetMemoryLimit(rt, 32u << 20); JS_SetMaxStackSize(rt, 512 * 1024);
    JSContext *c = JS_NewContextRaw(rt);
    JS_AddIntrinsicBaseObjects(c); JS_AddIntrinsicDate(c); JS_AddIntrinsicEval(c); JS_AddIntrinsicRegExp(c); JS_AddIntrinsicJSON(c); JS_AddIntrinsicMapSet(c);
    JSValue g = JS_GetGlobalObject(c);
    JS_SetPropertyStr(c, g, "dnsResolve", JS_NewCFunctionMagic(c, ask, "dnsResolve", 1, JS_CFUNC_generic_magic, 'D'));
    JS_SetPropertyStr(c, g, "myIpAddress", JS_NewCFunctionMagic(c, ask, "myIpAddress", 0, JS_CFUNC_generic_magic, 'M'));
#if defined(__linux__) && defined(__x86_64__)
    if (argc > 1 && !strcmp(argv[1], "--i386"))
        if (mmap((void *)0x10000000, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0) == MAP_FAILED) return 4;
#endif
    const char *box = sandbox(); say('B', box);
    if (argc > 1 && !strcmp(argv[1], "--escape")) { FILE *f = fopen("/etc/passwd", "r"); say('X', f ? "OPENED A FILE" : strerror(errno)); }
#if defined(__linux__) && defined(__x86_64__)
    if (argc > 1 && !strcmp(argv[1], "--i386")) {        /* i386's chmod(path, 0777), below 4 GB */
        char *low = (char *)0x10000000; long r = 15;
        memcpy(low, "/tmp/oosockets-pac-arch", 24);
        __asm__ volatile ("int $0x80" : "+a"(r) : "b"((long)low), "c"(0777L) : "memory", "r8", "r9", "r10", "r11");
        say('X', r == 0 ? "CHANGED A FILE'S MODE" : "AN i386 CALL CAME BACK");
    }
#endif
    run(c, LIB, sizeof LIB - 1, "lib", 0); run(c, s, n, "pac", 0); run(c, q, m, "call", 1);
    return 0;
}
