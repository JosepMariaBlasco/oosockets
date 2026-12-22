/* lp URL...: what libproxy (loaded with dlopen, as ooSockets would) says for each URL, and how long it took (probes/libproxy, v65) */
#include <dlfcn.h>
#include <stdio.h>
#include <time.h>
typedef void *(*fnew)(void); typedef char **(*fget)(void *, const char *); typedef void (*ffree)(char **); typedef void (*fdel)(void *);
static double now(void){struct timespec t; clock_gettime(CLOCK_MONOTONIC,&t); return t.tv_sec+t.tv_nsec/1e9;}
int main(int argc, char **argv) {
  void *lib = dlopen("libproxy.so.1", RTLD_NOW);
  if (!lib) lib = dlopen("libproxy.so", RTLD_NOW);   /* OpenBSD: libproxy.so.2.0 */
  if (!lib) { printf("no libproxy: %s\n", dlerror()); return 1; }
  fnew n = (fnew)dlsym(lib, "px_proxy_factory_new"); fget g = (fget)dlsym(lib, "px_proxy_factory_get_proxies");
  ffree fr = (ffree)dlsym(lib, "px_proxy_factory_free_proxies"); fdel d = (fdel)dlsym(lib, "px_proxy_factory_free");
  double t0 = now(); void *f = n(); printf("factory %.3f s\n", now() - t0);
  for (int i = 1; i < argc; i++) {
    t0 = now(); char **p = g(f, argv[i]); printf("%s ->", argv[i]);
    for (int j = 0; p && p[j]; j++) printf(" %s", p[j]);
    printf("  (%.3f s)\n", now() - t0); if (p) fr(p);
  }
  d(f); return 0;
}
