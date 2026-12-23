/* accounts.cpp: what proxyauth.h says for accounts that cannot log on, on this
   system: is the refusal "the end" (denied), or does ooSockets go on to the next
   method? Against accounts.sh's Kerberos server. Rony's check of v90, 23/12/2026. */
#ifdef _WIN32
  #define SECURITY_WIN32
  #define WIN32_LEAN_AND_MEAN
  #define NOMINMAX
  #include <windows.h>
  #include <security.h>
#endif
#include "digest.h"
#include "proxyauth.h"
#include <stdio.h>
using namespace proxyauth;

static void ask(const char *title, const char *user, const char *password, const char *realm = "EXAMPLE.TEST")
{
    Settings s;
    s.user = user; s.password = password; s.domain = realm;
    s.host = "proxy.example.test"; s.random = "12345678";
    Logon l(s);
    Answer a = l.step("");
    printf("%-26s %s  %s\n", title, a.status != Answer::NO ? "token  " : a.denied ? "THE END" : "goes on", a.text.c_str());
    fflush(stdout);
}

int main()
{
    ask("right password", "ana", "secret-test");
    ask("wrong password", "ana", "wrong");
    ask("unknown user", "nobody", "secret-test");
    ask("locked", "lena", "secret-test");
    ask("locked, wrong password", "lena", "wrong");
    ask("account expired", "olga", "secret-test");
    ask("password expired", "paul", "secret-test");
    ask("unknown realm", "ana", "secret-test", "NOWHERE.TEST");
    return 0;
}
