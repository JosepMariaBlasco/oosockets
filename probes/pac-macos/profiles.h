// The ways to confine a process on macOS that are compared. confineBy(MODE):
// "" if it took it, or why it did not.
#include <sandbox.h>
#include <sys/syscall.h>
#include <string>
#include <cstring>
#include <cerrno>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#define STR2(x) #x
#define STR(x) STR2(x)
#define N(x) " (syscall-number " STR(x) ")"
static const char DENY[] = "(version 1)(deny default)";
// "deny default", and no system call but these (as WebKit's profiles do)
#define CALLS N(SYS_read) N(SYS_write) N(SYS_read_nocancel) N(SYS_write_nocancel) N(SYS_exit) \
    N(SYS_munmap) N(SYS_mmap) N(SYS_madvise) N(SYS_mprotect) N(SYS_gettimeofday) N(SYS_sigreturn)
static const char LISTED[] = "(version 1)(deny default)(deny syscall-unix)(allow syscall-unix" CALLS ")";
static const char KILLED[] = "(version 1)(deny default)(deny syscall-unix (with send-signal SIGKILL))(allow syscall-unix" CALLS ")";
// and no Mach trap but those that memory, the clock and the end need
static const char TRAPS[] = "(version 1)(deny default)(deny syscall-unix (with send-signal SIGKILL))(allow syscall-unix" CALLS ")"
    "(deny syscall-mach (with send-signal SIGKILL))(allow syscall-mach (machtrap-number MSC__kernelrpc_mach_vm_allocate_trap)"
    " (machtrap-number MSC__kernelrpc_mach_vm_deallocate_trap) (machtrap-number MSC__kernelrpc_mach_vm_map_trap)"
    " (machtrap-number MSC__kernelrpc_mach_vm_protect_trap) (machtrap-number MSC__kernelrpc_mach_vm_purgable_control_trap)"
    " (machtrap-number MSC_mach_timebase_info_trap))";
static std::string confineBy(const char *mode)
{
    if (!strcmp(mode, "none")) return "";
    const char *what = !strcmp(mode, "pure") ? kSBXProfilePureComputation : !strcmp(mode, "deny") ? DENY
        : !strcmp(mode, "listed") ? LISTED : !strcmp(mode, "killed") ? KILLED : TRAPS;
    char *why = nullptr;
    if (sandbox_init(what, !strcmp(mode, "pure") ? SANDBOX_NAMED : 0, &why) == 0) return "";
    std::string s = why ? why : strerror(errno);
    return s.empty() ? "?" : s;
}
