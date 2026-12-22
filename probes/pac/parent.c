/* The program's side: starts the helper, answers its lookups, kills it at the timeout. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <time.h>
#include <unistd.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/wait.h>
extern char **environ;
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
int main(int ac, char **av)
{
    double t0 = now(), end = t0 + atof(av[2]); int s[2]; pid_t pid; char box[64] = "", ans[8300] = "TIMEOUT: killed"; int asked = 0;
    signal(SIGPIPE, SIG_IGN);
    socketpair(AF_UNIX, SOCK_STREAM, 0, s); fcntl(s[0], F_SETFD, FD_CLOEXEC); fcntl(s[1], F_SETFD, FD_CLOEXEC);
    posix_spawn_file_actions_t fa; posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_adddup2(&fa, s[1], 0); posix_spawn_file_actions_adddup2(&fa, s[1], 1);
    char *args[] = { (char *)"oosockets-pac", ac > 3 ? av[3] : NULL, NULL }; char *env[] = { getenv("TZ") ? getenv("TZ") - 3 : NULL, NULL };
    int rc = posix_spawn(&pid, "./helper", &fa, NULL, args, env); close(s[1]); if (rc) { printf("spawn: %s\n", strerror(rc)); return 1; }
    FILE *f = fopen(av[1], "rb"); fseek(f, 0, SEEK_END); size_t n = (size_t)ftell(f); rewind(f); char *b = malloc(n); if (fread(b, 1, n, f) != n) return 1;
    const char *call = "String(FindProxyForURL('https://www.example.com/','www.example.com'))"; char h[64];
    int k = snprintf(h, sizeof h, "%zu %zu\n", n, strlen(call)); write(s[0], h, k);
    for (size_t o = 0; o < n;) { ssize_t w = write(s[0], b + o, n - o); if (w <= 0) break; o += w; } write(s[0], call, strlen(call));
    char l[8300]; size_t u = 0;
    for (;;) {
        double left = end - now(); struct pollfd p = { s[0], POLLIN, 0 };
        if (left <= 0) break;
        if (poll(&p, 1, (int)left + 1) <= 0) continue;
        char c; if (read(s[0], &c, 1) != 1) { strcpy(ans, "THE HELPER DIED"); break; }
        if (c != '\n') { if (u < sizeof l - 1) l[u++] = c; continue; }
        l[u] = 0; u = 0;
        if (l[0] == 'B') snprintf(box, sizeof box, "%.60s", l + 2);
        else if (l[0] == 'D' || l[0] == 'M') { asked++; const char *a = l[0] == 'M' ? "192.0.2.7\n" : strstr(l, "nothere") ? "\n" : "10.1.2.3\n"; write(s[0], a, strlen(a)); }
        else { snprintf(ans, sizeof ans, "%.8000s", l); break; }
    }
    kill(pid, SIGKILL); int st; waitpid(pid, &st, 0);
    printf("%-48.48s %7.1f ms  lookups %d  [%s]%s\n", ans, now() - t0, asked, box, !strcmp(ans, "THE HELPER DIED") && WIFSIGNALED(st) ? strsignal(WTERMSIG(st)) : "");
    return 0;
}
