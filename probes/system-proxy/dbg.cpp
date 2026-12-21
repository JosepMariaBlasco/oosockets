#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <stdio.h>
#include "sysproxy.h"
int main(int c, char **v) { for (auto &x : systemProxy(v[1], 10000, c > 2)) printf("[%s]\n", x.c_str()); }
