/* messages.cpp: SOCKS5 with Kerberos (RFC 1961) by src/proxyauth.h on its own,
   on every system, against server.cpp.
     messages ADDRESS PORT [USER PASSWORD]      without them, the ticket
   Each line: ok or BAD. Exit: how many BAD.                                 */
#ifdef _WIN32
  #define SECURITY_WIN32
  #define WIN32_LEAN_AND_MEAN
  #define NOMINMAX
  #include <winsock2.h>
  #include <ws2tcpip.h>
  #include <windows.h>
  #include <security.h>
  #include <bcrypt.h>
  #ifdef _MSC_VER
    #pragma comment(lib, "bcrypt.lib")
  #endif
  typedef SOCKET sock;
#else
  #include <arpa/inet.h>
  #include <netinet/in.h>
  #include <netinet/tcp.h>
  #include <signal.h>
  #include <sys/socket.h>
  #include <unistd.h>
  typedef int sock;
  #define closesocket close
#endif
#include "../../src/digest.h"
#include "../../src/proxyauth.h"
#include <stdio.h>
#include <stdlib.h>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
using namespace proxyauth;

static sock fd;
static int bad = 0, port;
static const char *address, *user = nullptr, *password = "";
static std::string why;
static std::unique_ptr<Logon> logon;
static std::mutex both;                      // as ooSockets: one lock for both ways

static void result(bool good, const std::string &what)
{
    bad += !good;
    printf("%s %s%s%s\n", good ? "ok " : "BAD", what.c_str(), good ? "" : ": ", good ? "" : why.c_str());
    fflush(stdout);
    why.clear();
}

static bool put(const std::string &s)
{
    for (size_t i = 0; i < s.size(); )
    {
        long n = (long)send(fd, s.data() + i, (int)(s.size() - i), 0);
        if (n <= 0)
        {
            why = "send";
            return false;
        }
        i += (size_t)n;
    }
    return true;
}

static bool get(char *p, size_t n)
{
    while (n > 0)
    {
        long r = (long)recv(fd, p, (int)n, 0);
        if (r <= 0)
        {
            why = "closed";
            return false;
        }
        p += r;
        n -= (size_t)r;
    }
    return true;
}

static bool say(int type, const std::string &t)
{
    std::string s("\1", 1);
    s += (char)type;
    s += (char)(t.size() >> 8);
    s += (char)(t.size() & 255);
    return put(s + t);
}

static bool hear(int type, std::string &t)
{
    char h[4];
    if (!get(h, 4))
    {
        return false;
    }
    t.assign((size_t)(unsigned char)h[2] << 8 | (unsigned char)h[3], '\0');
    if (h[0] != 1 || h[1] != type)
    {
        why = "another type";
        return false;
    }
    return t.empty() || get(&t[0], t.size());
}

static bool wrap(const std::string &d, bool encipher, std::string &out)
{
    std::lock_guard<std::mutex> guard(both);
    bool good = logon->wrap(d.data(), d.size(), encipher, out);
    why = good ? why : "wrap";
    return good;
}

static bool unwrap(const std::string &d, std::string &out, bool &enciphered)
{
    std::lock_guard<std::mutex> guard(both);
    bool good = logon->unwrap(d, out, enciphered);
    why = good ? why : "unwrap";
    return good;
}

// The logon: what the last step said.
static Answer begin(const std::string &service, bool datagrams = false)
{
    Settings s;
    s.messages = true;
    s.datagrams = datagrams;
    s.service = service;
    s.host = "proxy.example.test";
    s.loggedOn = user == nullptr;
    s.user = user == nullptr ? "" : user;
    s.password = password;
#ifdef _WIN32
    s.domain = "EXAMPLE.TEST";
#endif
    s.random = "12345678";
    logon.reset(new Logon(s));
    fd = socket(AF_INET, SOCK_STREAM, 0);
    int one = 1;
    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, (const char *)&one, sizeof(one));
    struct sockaddr_in a;
    memset(&a, 0, sizeof(a));
    a.sin_family = AF_INET;
    a.sin_port = htons((unsigned short)port);
    inet_pton(AF_INET, address, &a.sin_addr);
    char h[2];
    if (connect(fd, (struct sockaddr *)&a, sizeof(a)) != 0 || !put(std::string("\5\1\1", 3)) || !get(h, 2) || h[1] != 1)
    {
        return no("no server");
    }
    std::string in;
    for (;;)
    {
        Answer x = logon->step(in);
        if (x.status == Answer::NO || (!x.token.empty() && !say(1, x.token)) || x.status == Answer::DONE)
        {
            return x;
        }
        if (!hear(1, in))
        {
            return no(why);
        }
    }
}

static std::string pattern(size_t n, unsigned seed)
{
    std::string s(n, '\0');
    for (char &c : s)
    {
        seed = seed * 1103515245u + 12345u;
        c = (char)(seed >> 16);
    }
    return s;
}

static void level(int n)
{
    std::string l = n == 1 ? "signed, " : "enciphered, ", s, t, last;
    bool encipher = n == 2, e = false;
    Answer a = begin(n == 1 ? "socks" : "rcmd");
    why = a.text;
    result(a.status == Answer::DONE, l + "the logon");
    if (a.status != Answer::DONE)
    {
        return;
    }
    bool good = wrap(std::string(1, (char)n), false, s) && say(2, s) && hear(2, s) && unwrap(s, t, e) && t == std::string(1, (char)n) && !e;
    result(good, l + "the agreement");
    good = good && wrap(std::string("\5\1\0\1\1\2\3\4\0\120", 10), encipher, s) && say(3, s) && hear(3, s) && unwrap(s, t, e)
        && t.size() == 10 && t[1] == 0 && e == encipher;
    result(good, l + "CONNECT");
    if (!good)
    {
        return;
    }
    result(!wrap("", encipher, s), l + "an empty message is not made");
    size_t most = logon->longest(encipher), sizes[] = {1, 7, 15, 16, 17, 1000, 4096, 65000, most}, longest = 0;
    for (size_t k : sizes)
    {
        std::string d = pattern(k, (unsigned)k);
        good = good && wrap(d, encipher, s) && s.size() <= 65535 && (!encipher || k < 17 || s.find(d.substr(0, 16)) == std::string::npos)
            && say(3, s) && hear(3, last) && unwrap(last, t, e) && t == d && e == encipher;
        longest = s.size();
    }
    result(good && most > 65000, l + "every size, " + std::to_string(most) + " at most, then " + std::to_string(longest));
    result(!unwrap(last, t, e), l + "a message that comes twice");
    // one thread writes and another reads, at once
    const int count = 256;
    good = true;
    std::string whyIn;
    std::thread reader([&]
    {
        std::string f, d;
        bool c;
        for (int k = 0; k < count; k++)
        {
            if (!hear(3, f) || !unwrap(f, d, c) || d.size() != 65000 || d[64999] != (char)k)
            {
                good = false;
                whyIn = "message " + std::to_string(k);
                shutdown(fd, 2);
                return;
            }
        }
    });
    std::string d = pattern(65000, 9);
    for (int k = 0; k < count && good; k++)
    {
        d[64999] = (char)k;
        if (!wrap(d, encipher, s) || !say(3, s))
        {
            break;
        }
    }
    reader.join();
    why = whyIn;
    result(good, l + "16 MB there and back");
    if (good && wrap("spoilt here", encipher, s) && say(3, s) && hear(3, s))
    {
        s[s.size() / 2] = (char)(s[s.size() / 2] ^ 1);
        result(!unwrap(s, t, e), l + "a message that was changed");
    }
    // the first of two is left out
    good = wrap("one", encipher, s) && say(3, s) && hear(3, s) && wrap("two", encipher, s) && say(3, s) && hear(3, s);
    result(good && !unwrap(s, t, e), l + "a message after one that is missing");
    closesocket(fd);
}

// As datagrams (UDP ASSOCIATE), which get lost and overtake each other: taken all
// the same, but each only once.
static void datagrams(int n)
{
    std::string s, t, f[5], l = n == 1 ? "signed datagrams" : "datagrams";
    bool e = false, encipher = n == 2;
    Answer a = begin(n == 1 ? "socks" : "rcmd", true);
    why = a.text;
    result(a.status == Answer::DONE, l + ", the logon");
    bool good = a.status == Answer::DONE && wrap(std::string(1, (char)n), false, s) && say(2, s) && hear(2, s) && unwrap(s, t, e)
        && wrap(std::string("\5\1\0\1\1\2\3\4\0\120", 10), encipher, s) && say(3, s) && hear(3, s) && unwrap(s, t, e);
    for (int k = 0; k < 5; k++)
    {
        good = good && wrap(std::string(3, (char)('a' + k)), encipher, s) && say(3, s) && hear(3, f[k]);
    }
    result(good, l + ", five");
    if (good)
    {
        result(unwrap(f[1], t, e) && t == "bbb" && e == encipher, l + ", after one that is missing");
        result(unwrap(f[0], t, e) && t == "aaa" && e == encipher, l + ", one that comes late");
        result(!unwrap(f[1], t, e) && !unwrap(f[0], t, e), l + ", two that come twice");
        s = f[3];
        s[s.size() / 2] = (char)(s[s.size() / 2] ^ 1);
        result(!unwrap(s, t, e), l + ", one that was changed");
        result(unwrap(f[4], t, e) && t == "eee" && unwrap(f[3], t, e) && t == "ddd", l + ", and those after it");
    }
    size_t sizes[] = {1, 12, 15, 16, 17, 31, 32, 33, 47, 48, 1200, 9000, 65000};
    for (size_t k : sizes)
    {
        std::string d = pattern(k, (unsigned)k);
        good = good && wrap("lost", encipher, s) && say(3, s) && hear(3, s) && wrap(d, encipher, s) && say(3, s) && hear(3, s)
            && unwrap(s, t, e) && t == d && e == encipher;
    }
    result(good, l + ", every size, each after one that is missing");
    // a gap longer than what is remembered, and one from before it
    good = good && wrap("old", encipher, s) && say(3, s) && hear(3, f[0]);
    for (int k = 0; k < 1100; k++)
    {
        good = good && wrap("x", encipher, s) && say(3, s) && hear(3, f[1]);
    }
    result(good && unwrap(f[1], t, e) && !unwrap(f[1], t, e) && !unwrap(f[0], t, e), l + ", one that is too old");
    closesocket(fd);
}

int main(int argc, char **argv)
{
    address = argv[1];
    port = atoi(argv[2]);
    if (argc > 4)
    {
        user = argv[3];
        password = argv[4];
    }
#ifdef _WIN32
    WSADATA w;
    WSAStartup(0x202, &w);
#else
    signal(SIGPIPE, SIG_IGN);
    if (user != nullptr && gssLibrary().acquire_cred_with_password == nullptr)
    {
        puts("(this system's library takes no password)");
        return 0;
    }
#endif
    printf("== %s\n", user == nullptr ? "with a ticket" : "with a password");
    Answer a = begin("nothere");
    why = a.text + (a.unknown ? "" : " (not told as unknown)");
    result(a.status == Answer::NO && a.unknown && !a.denied, "a service that Kerberos does not know");
    closesocket(fd);
    level(1);
    level(2);
    datagrams(1);
    datagrams(2);
    printf("bad: %d\n", bad);
    return bad;
}
