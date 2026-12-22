// desk: what sysproxy.h reads of this desktop's proxy settings, "|" between its
// texts. "desk thread": read in a thread of its own, as ooSockets does.
#include <cstdio>
#include <cstring>
#include <thread>
#include "../../src/sysproxy.h"
int main(int argc, char **)
{
    ProxyAnswer a;
    std::thread([&a] { a = systemProxy("https://a.example/", 1000, true); }).join();
    if (argc > 1) { std::thread([&a] { a = systemProxy("https://a.example/", 1000, true); }).join(); }
    for (size_t i = 0; i < a.size(); i++) { printf("%s%s", i > 0 ? "|" : "", a[i].c_str()); }
    printf("\n");
    return 0;
}
