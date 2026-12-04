/* apicallers: callers through the API while Rexx activities spin.

   apicallers <threads> <spinners> <seconds>

   The host creates one interpreter. A Rexx program started from it begins
   <spinners> activities that only run clauses (each yields its time slice
   to whoever waits). Then <threads> native threads attach to the instance,
   each calling a small routine again and again (AttachThread, CallRoutine,
   DetachThread: the hasApiWaiters() path), for <seconds>. Each thread
   counts its calls and notes the longest one.

   Prints the calls in all, the fewest and most of a thread, the longest
   call, and the rounds the spinners made. A starved API caller shows as a
   thread with few calls or a long call; a lost wake-up as a run that never
   ends (run it under "timeout"). */

#include <oorexxapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <atomic>
#include <chrono>
#include <thread>
#include <vector>

static RexxInstance *instance;
static RexxRoutineObject routine;      // kept by the instance
static std::atomic<bool> stopping(false);

struct Caller { long calls = 0; double longest = 0; };

static double now()
{
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

static void caller(Caller *c)
{
    while (!stopping.load())
    {
        double start = now();
        RexxThreadContext *tc;
        if (!instance->AttachThread(&tc))
        {
            fprintf(stderr, "AttachThread failed\n");
            exit(2);
        }
        RexxArrayObject args = tc->NewArray(1);
        tc->ArrayPut(args, tc->WholeNumberToObject(c->calls), 1);
        RexxObjectPtr r = tc->CallRoutine(routine, args);
        if (tc->CheckCondition() || r == NULLOBJECT)
        {
            fprintf(stderr, "the routine failed\n");
            exit(2);
        }
        tc->DetachThread();
        double took = now() - start;
        if (took > c->longest) c->longest = took;
        c->calls++;
    }
}

int main(int argc, char **argv)
{
    int threads = argc > 1 ? atoi(argv[1]) : 8;
    int spinners = argc > 2 ? atoi(argv[2]) : 4;
    double seconds = argc > 3 ? atof(argv[3]) : 2;

    RexxThreadContext *tc;
    if (!RexxCreateInterpreter(&instance, &tc, NULL))
    {
        fprintf(stderr, "RexxCreateInterpreter failed\n");
        return 2;
    }

    // the spinners, started from Rexx; .local is the instance's
    const char *spin =
        "use arg n\n"
        ".local~stop = .false; .local~spun = 0\n"
        "do n; .Spinner~new~start('spin'); end\n"
        "return 0\n"
        "::class Spinner\n"
        "::method spin unguarded\n"
        "  r = 0\n"
        "  do until .local~stop == .true; do 20; nop; end; r += 1; end\n"
        "  .local~spun += r\n";
    const char *stop =
        ".local~stop = .true\n"
        "call sysSleep 0.5\n"
        "return .local~spun\n";
    const char *work =
        "use arg i\n"
        "s = 0; do j = 1 to 10; s += j; end\n"
        "return s + i\n";

    RexxRoutineObject spinR = tc->NewRoutine("spin", spin, strlen(spin));
    RexxRoutineObject stopR = tc->NewRoutine("stop", stop, strlen(stop));
    routine = tc->NewRoutine("work", work, strlen(work));
    tc->RequestGlobalReference(spinR);
    tc->RequestGlobalReference(stopR);
    tc->RequestGlobalReference(routine);

    RexxArrayObject a = tc->NewArray(1);
    tc->ArrayPut(a, tc->WholeNumberToObject(spinners), 1);
    tc->CallRoutine(spinR, a);
    if (tc->CheckCondition()) { fprintf(stderr, "spin failed\n"); return 2; }

    // the main thread lets go of the instance while the callers run
    tc->DetachThread();

    std::vector<Caller> callers(threads);
    std::vector<std::thread> ids;
    for (auto &c : callers) ids.emplace_back(caller, &c);
    std::this_thread::sleep_for(std::chrono::duration<double>(seconds));
    stopping = true;
    for (auto &t : ids) t.join();

    instance->AttachThread(&tc);
    RexxObjectPtr spun = tc->CallRoutine(stopR, NULLOBJECT);
    wholenumber_t rounds = 0;
    tc->ObjectToWholeNumber(spun, &rounds);

    long total = 0, lo = -1, hi = 0; double longest = 0;
    for (auto &c : callers)
    {
        total += c.calls;
        if (lo < 0 || c.calls < lo) lo = c.calls;
        if (c.calls > hi) hi = c.calls;
        if (c.longest > longest) longest = c.longest;
    }
    printf("%d API threads, %d spinners, %g s: %ld calls; fewest %ld, most %ld; longest call %.1f ms; spinners %ld rounds\n",
           threads, spinners, seconds, total, lo, hi, longest * 1000, (long)rounds);
    tc->DetachThread();
    instance->Terminate();
    return 0;
}
