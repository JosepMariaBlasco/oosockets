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
// TRAPS, and nothing about other processes (parent-path)
static const std::string FINAL = std::string(TRAPS) + "(deny process-info*)";
// the same, but what is not allowed only fails: no report of a crash
static std::string quiet()
{
    std::string s = FINAL, k = " (with send-signal SIGKILL)"; size_t i;
    while ((i = s.find(k)) != std::string::npos) s.erase(i, k.size());
    return s;
}
static const std::string QUIET = quiet();
// setrlimit refuses less than what the process has reserved already: that, and
// so much more. "" or why not
#include <sys/resource.h>
#include <mach/mach.h>
static std::string limitMemory(int which, uint64_t more, std::string *said = nullptr)
{
    uint64_t low = 0, high = 1ull << 47;                // refused, taken
    rlimit was; getrlimit(which, &was);
    while (high - low > (1u << 20)) {
        uint64_t mid = (low + high) / 2; rlimit r = { mid, was.rlim_max };
        (setrlimit(which, &r) == 0 ? high : low) = mid;
    }
    rlimit r = { high + more, high + more };
    if (setrlimit(which, &r) != 0) return "setrlimit " + std::to_string(errno);
    task_vm_info_data_t t; mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
    task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&t, &n);
    if (said) *said = "had " + std::to_string(high >> 20) + " MB (task_info: " + std::to_string(t.virtual_size >> 20) + ")";
    return "";
}
static std::string confineBy(const char *mode)
{
    if (!strcmp(mode, "none")) return "";
    const char *what = !strcmp(mode, "pure") ? kSBXProfilePureComputation : !strcmp(mode, "deny") ? DENY
        : !strcmp(mode, "listed") ? LISTED : !strcmp(mode, "killed") ? KILLED : !strcmp(mode, "traps") ? TRAPS : !strcmp(mode, "final") ? FINAL.c_str() : QUIET.c_str();
    char *why = nullptr;
    if (sandbox_init(what, !strcmp(mode, "pure") ? SANDBOX_NAMED : 0, &why) == 0) return "";
    std::string s = why ? why : strerror(errno);
    return s.empty() ? "?" : s;
}
