/* Before the engines' sources, unchanged: Solaris' and illumos' <sys/procset.h> has a POP_XOR too. */
#if defined(__sun)
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/procset.h>
#include <alloca.h>
#include <string.h>
#define b64_encode engine_b64_encode        /* Solaris 11.4: <string.h> has them */
#define b64_decode engine_b64_decode
#define POP_DIFF engine_POP_DIFF
#define POP_AND engine_POP_AND
#define POP_OR engine_POP_OR
#define POP_XOR engine_POP_XOR
#endif
