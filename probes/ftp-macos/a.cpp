#include <cstdio>
#include "../../src/sysproxy.h"
int main() { for (const char *u : {"ftp://a.example/", "https://a.example/", "ftp://x.local/"}) { printf("%s ->", u); for (auto &s : systemProxy(u, 3000, false)) printf(" [%s]", s.c_str()); printf("\n"); } }
