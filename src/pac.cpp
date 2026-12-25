/*----------------------------------------------------------------------------*/
/*                                                                            */
/* Copyright (c) 2026 Rexx Language Association. All rights reserved.         */
/*                                                                            */
/* This program and the accompanying materials are made available under       */
/* the terms of the Common Public License v1.0 which accompanies this         */
/* distribution. A copy is also available at the following address:           */
/* https://www.oorexx.org/license.html                                        */
/*                                                                            */
/* Redistribution and use in source and binary forms, with or                 */
/* without modification, are permitted provided that the following            */
/* conditions are met:                                                        */
/*                                                                            */
/* Redistributions of source code must retain the above copyright             */
/* notice, this list of conditions and the following disclaimer.              */
/* Redistributions in binary form must reproduce the above copyright          */
/* notice, this list of conditions and the following disclaimer in            */
/* the documentation and/or other materials provided with the distribution.   */
/*                                                                            */
/* Neither the name of Rexx Language Association nor the names                */
/* of its contributors may be used to endorse or promote products             */
/* derived from this software without specific prior written permission.      */
/*                                                                            */
/* THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS        */
/* "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT          */
/* LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS          */
/* FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT   */
/* OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,      */
/* SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED   */
/* TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA,        */
/* OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY     */
/* OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING    */
/* NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS         */
/* SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.               */
/*                                                                            */
/*----------------------------------------------------------------------------*/

/* oosockets-pac: the program that runs a proxy script (PAC) for Network~proxyFor
   on the Unix systems other than macOS, which have no JavaScript engine of the
   system's own (Rony, 22/12/2026). The library starts it, one for each question,
   with nothing but a socket to itself, and ends it (see "Proxy scripts" in
   oosockets.cpp). The engine is QuickJS-ng, unchanged.

   A script comes from the network, and an engine has had, and will have, faults
   that a script can use. So before it looks at the script, the program gives up
   all it does not need: what is left is to compute, and to talk to the library,
   which does not trust what it hears.

   It hears:  "LENGTH LENGTH LENGTH\n", then the script, the URL and the host.
   It says, a line each:
     "4 NAME", "6 NAME"   dnsResolve's, dnsResolveEx's; it waits for a line: the
                          address (the addresses, between ";"), or an empty one.
                          Each is asked once: scripts look at the same host in
                          every isInNet
     "m", "n"             myIpAddress's, myIpAddressEx's; as well
     "R TEXT"             what FindProxyForURL returned: the end
     "E TEXT"             the script failed: the end                          */

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/time.h>
#include <sys/resource.h>
#include <map>
#include <string>
#include "quickjs.h"

#if defined(__linux__)
  #include <sys/mman.h>
  #include <sys/prctl.h>
  #include <sys/syscall.h>
  #include <linux/audit.h>
  #include <linux/filter.h>
  #include <linux/seccomp.h>
  // The numbers of the system calls are one architecture's alone: from x86_64,
  // int $0x80 makes i386's, where 15 is chmod and not rt_sigreturn (Rony,
  // 22/12/2026). One that is not here does not build: no filter without it.
  #if defined(__x86_64__)
    #define OUR_ARCH AUDIT_ARCH_X86_64
  #elif defined(__i386__)
    #define OUR_ARCH AUDIT_ARCH_I386
  #elif defined(__aarch64__) && defined(__AARCH64EL__)
    #define OUR_ARCH AUDIT_ARCH_AARCH64
  #elif defined(__arm__) && defined(__ARMEL__)
    #define OUR_ARCH AUDIT_ARCH_ARM
  #elif defined(__powerpc64__) && defined(__LITTLE_ENDIAN__)
    #define OUR_ARCH AUDIT_ARCH_PPC64LE
  #elif defined(__s390x__)
    #define OUR_ARCH AUDIT_ARCH_S390X
  #elif defined(__riscv) && __riscv_xlen == 64
    #define OUR_ARCH AUDIT_ARCH_RISCV64
  #else
    #error "seccomp: which AUDIT_ARCH is this?"
  #endif
#elif defined(__FreeBSD__)
  #include <sys/capsicum.h>
#elif defined(__sun)
  #include <priv.h>
#endif

static const size_t MAX_SCRIPT = 1u << 20;       // Chromium's
static const size_t MAX_LINE = 8192;

// PAC's functions, but for those that ask the library: Netscape's of 1996, and
// Microsoft's for IPv6 ("...Ex"), with what the browsers' do (Chromium's
// pac_js_library.h, proxy_resolver_v8.cc). alert says nothing to anybody.
static const char LIBRARY[] = R"JS(
"use strict";
(function (all) {
  function bytes4(text) {
    var m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(text), out = [], i;
    if (m === null) return null;
    for (i = 1; i <= 4; i++) { if (+m[i] > 255) return null; out.push(+m[i]); }
    return out;
  }
  // an address as its 4 or 16 numbers; null, it is none
  function bytes(text) {
    var b, last, half, sides, out = [], i, n;
    text = String(text);
    if (text.indexOf(":") < 0) return bytes4(text);
    i = text.lastIndexOf(":");
    if (text.indexOf(".") >= 0) {
      last = bytes4(text.substring(i + 1));
      if (last === null) return null;
      text = text.substring(0, i + 1) + (last[0] * 256 + last[1]).toString(16) + ":" + (last[2] * 256 + last[3]).toString(16);
    }
    sides = text.split("::");
    if (sides.length > 2) return null;
    for (half = 0; half < sides.length; half++) {
      b = sides[half] === "" ? [] : sides[half].split(":");
      if (half === 1) {
        n = 8 - out.length / 2 - b.length;
        if (n < 1) return null;
        for (i = 0; i < n; i++) out.push(0, 0);
      }
      for (i = 0; i < b.length; i++) {
        if (!/^[0-9a-fA-F]{1,4}$/.test(b[i])) return null;
        n = parseInt(b[i], 16);
        out.push(n >> 8, n & 255);
      }
    }
    return out.length === 16 ? out : null;
  }
  function mapped(b) { return b.length === 16 ? b : [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255].concat(b); }
  function compare(a, b) {
    var i;
    if (a.length !== b.length) return b.length - a.length;       // IPv6 first
    for (i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i] - b[i];
    return 0;
  }
  var DAYS = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
  var MONTHS = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
  // the arguments without "GMT" at their end, and the numbers of now
  function moment(args) {
    var list = Array.prototype.slice.call(args), d = new Date(), gmt = list[list.length - 1] === "GMT";
    if (gmt) list.pop();
    return { list: list, year: gmt ? d.getUTCFullYear() : d.getFullYear(), month: gmt ? d.getUTCMonth() : d.getMonth(),
             date: gmt ? d.getUTCDate() : d.getDate(), day: gmt ? d.getUTCDay() : d.getDay(),
             hour: gmt ? d.getUTCHours() : d.getHours(), minute: gmt ? d.getUTCMinutes() : d.getMinutes(),
             second: gmt ? d.getUTCSeconds() : d.getSeconds() };
  }
  // from..to, or, if from is after to, over the end and from the beginning
  function within(from, now, to) { return from <= to ? from <= now && now <= to : now >= from || now <= to; }
  // the parts of a date, in any order: which they are, and their number and now's
  function dated(parts, now) {
    var kinds = 0, value = 0, today = 0, i, n;
    for (i = 0; i < parts.length; i++) {
      n = MONTHS.indexOf(parts[i]);
      if (n >= 0) { kinds |= 2; value += n * 100; today += now.month * 100; continue; }
      n = parseInt(parts[i], 10);
      if (!(n >= 1)) return null;
      if (n < 32) { kinds |= 1; value += n; today += now.date; }
      else { kinds |= 4; value += n * 10000; today += now.year * 10000; }
    }
    return { kinds: kinds, value: value, today: today };
  }
  var f = {
    isPlainHostName: function (host) { return host.indexOf(".") < 0 && host.indexOf(":") < 0; },
    dnsDomainIs: function (host, domain) {
      return host.length >= domain.length && host.substring(host.length - domain.length) === domain;
    },
    localHostOrDomainIs: function (host, full) { return host === full || full.lastIndexOf(host + ".", 0) === 0; },
    dnsDomainLevels: function (host) { return host.split(".").length - 1; },
    isResolvable: function (host) { return all.dnsResolve(host) !== null; },
    isResolvableEx: function (host) { return all.dnsResolveEx(host) !== ""; },
    isInNet: function (host, pattern, mask) {
      var a = bytes4(host), p = bytes4(pattern), m = bytes4(mask), i;
      if (a === null) { host = all.dnsResolve(host); if (host === null) return false; a = bytes4(host); }
      if (a === null || p === null || m === null) return false;
      for (i = 0; i < 4; i++) if ((a[i] & m[i]) !== (p[i] & m[i])) return false;
      return true;
    },
    isInNetEx: function (address, prefix) {
      var m = /^(.*)\/(\d{1,3})$/.exec(prefix), a = bytes(address), p, bits, i, mask;
      if (m === null || a === null) return false;
      p = bytes(m[1]); bits = +m[2];
      if (p === null || bits > p.length * 8) return false;
      if (a.length !== p.length) { if (p.length === 4) bits += 96; a = mapped(a); p = mapped(p); }
      for (i = 0; i < a.length && bits > 0; i++, bits -= 8) {
        mask = bits >= 8 ? 255 : 256 - (1 << (8 - bits));
        if ((a[i] & mask) !== (p[i] & mask)) return false;
      }
      return true;
    },
    sortIpAddressList: function (list) {
      var parts = String(list).replace(/[ \t]/g, "").split(";").filter(function (s) { return s !== ""; }), i, b;
      for (i = 0; i < parts.length; i++) {
        b = bytes(parts[i]);
        if (b === null) return false;
        parts[i] = { text: parts[i], bytes: b };
      }
      if (parts.length === 0) return false;
      parts.sort(function (x, y) { return compare(x.bytes, y.bytes); });
      return parts.map(function (x) { return x.text; }).join(";");
    },
    shExpMatch: function (text, glob) {
      // no regular expression of the pattern: with many "*", it would not end
      var i = 0, j = 0, star = -1, mark = 0;
      text = String(text); glob = String(glob);
      while (i < text.length) {
        if (j < glob.length && glob.charAt(j) === "*") { star = j++; mark = i; }
        else if (j < glob.length && (glob.charAt(j) === "?" || glob.charAt(j) === text.charAt(i))) { i++; j++; }
        else if (star >= 0) { j = star + 1; i = ++mark; }
        else return false;
      }
      while (j < glob.length && glob.charAt(j) === "*") j++;
      return j === glob.length;
    },
    weekdayRange: function () {
      var now = moment(arguments), from = DAYS.indexOf(now.list[0]), to = now.list.length > 1 ? DAYS.indexOf(now.list[1]) : from;
      return from >= 0 && to >= 0 && within(from, now.day, to);
    },
    dateRange: function () {
      var now = moment(arguments), half = now.list.length >> 1, from, to;
      if (now.list.length === 0) return false;
      if (now.list.length === 1) { from = dated(now.list, now); return from !== null && from.value === from.today; }
      from = dated(now.list.slice(0, half), now); to = dated(now.list.slice(half), now);
      return from !== null && to !== null && from.kinds === to.kinds && within(from.value, from.today, to.value);
    },
    timeRange: function () {
      var now = moment(arguments), a = now.list.map(Number), n = a.length, t = (now.hour * 60 + now.minute) * 60 + now.second;
      if (n === 0) return false;
      if (n === 1) return now.hour === a[0];
      // two hours: the browsers do not go over midnight here
      if (n === 2) return a[0] <= now.hour && now.hour <= a[1];
      if (n === 4) return within((a[0] * 60 + a[1]) * 60, t, (a[2] * 60 + a[3]) * 60 + 59);
      if (n === 6) return within((a[0] * 60 + a[1]) * 60 + a[2], t, (a[3] * 60 + a[4]) * 60 + a[5]);
      throw new Error("timeRange: bad number of arguments");
    },
    alert: function () {}
  };
  // a script may have functions of its own with these names
  for (var name in f) Object.defineProperty(all, name, { value: f[name], writable: true, configurable: true, enumerable: true });
})(globalThis);
)JS";

#ifdef OOSOCKETS_TEST_SWITCHES
static bool noProcessorLimit = false;        // for the tests: as if the system refused it
#endif

// All that is not needed is given up here: false if it could not be, and then
// no script is run.
static bool confine()
{
    struct rlimit none = {0, 0}, cpu = {1, 1}, memory = {128u << 20, 128u << 20};
    // The engine's own limit of memory holds only while the engine is sound.
    // These two may fail: who started the program may have set less already.
    setrlimit(RLIMIT_DATA, &memory);
#if defined(RLIMIT_AS) && !defined(__NetBSD__)   // there, too little to start with
    setrlimit(RLIMIT_AS, &memory);
#endif
    // A second of the processor's, whatever the caller's timeout (Rony,
    // 23/12/2026); starting the engine takes a few ms of it, waiting none.
    int which = RLIMIT_CPU;
#ifdef OOSOCKETS_TEST_SWITCHES
    if (noProcessorLimit)
    {
        which = 9999;                        // no such limit: EINVAL
    }
#endif
    if (setrlimit(which, &cpu) != 0 || setrlimit(RLIMIT_CORE, &none) != 0 || setrlimit(RLIMIT_FSIZE, &none) != 0)
    {
        return false;
    }
#ifdef RLIMIT_NPROC
    if (setrlimit(RLIMIT_NPROC, &none) != 0)
    {
        return false;
    }
#endif
#if defined(__OpenBSD__)
    return pledge("stdio", nullptr) == 0;
#elif defined(__FreeBSD__)
    return cap_enter() == 0;
#elif defined(__linux__)
  #define ALLOW(n) BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, n, 0, 1), BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW)
    struct sock_filter filter[] = {
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, arch)),
        BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, OUR_ARCH, 1, 0),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
        BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, nr)),
  #if defined(__x86_64__)
        BPF_JUMP(BPF_JMP | BPF_JGE | BPF_K, 0x40000000, 0, 1),        // x32's
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
  #endif
        ALLOW(__NR_read), ALLOW(__NR_write), ALLOW(__NR_brk), ALLOW(__NR_munmap), ALLOW(__NR_mremap),
  #ifdef __NR_mmap
        ALLOW(__NR_mmap),
  #endif
  #ifdef __NR_mmap2
        ALLOW(__NR_mmap2),
  #endif
  #ifdef __NR_clock_gettime64
        ALLOW(__NR_clock_gettime64),
  #endif
  #ifdef __NR_futex_time64
        ALLOW(__NR_futex_time64),
  #endif
  #ifdef __NR_futex
        ALLOW(__NR_futex),
  #endif
        ALLOW(__NR_clock_gettime), ALLOW(__NR_gettimeofday), ALLOW(__NR_exit), ALLOW(__NR_exit_group),
        ALLOW(__NR_rt_sigreturn), ALLOW(__NR_madvise),
        BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS)
    };
    struct sock_fprog program = { (unsigned short)(sizeof(filter) / sizeof(filter[0])), filter };
    return prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) == 0 && prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &program) == 0;
#elif defined(__sun)
    // not even the basic privileges: no file, no socket, no fork, no exec
    priv_set_t *empty = priv_allocset();
    if (empty == nullptr)
    {
        return false;
    }
    priv_emptyset(empty);
    return setppriv(PRIV_SET, PRIV_PERMITTED, empty) == 0 && setppriv(PRIV_SET, PRIV_LIMIT, empty) == 0;
#else
    // NetBSD, DragonFly: no more descriptors than those it has. DragonFly opens
    // files all the same, so a script that the network offers is not run on
    // these two (see systemProxy).
    struct rlimit files = {3, 3};
    return setrlimit(RLIMIT_NOFILE, &files) == 0;
#endif
}

static void put(const char *s, size_t n)
{
    while (n > 0)
    {
        ssize_t r = write(1, s, n);
        if (r <= 0)
        {
            _exit(3);
        }
        s += r;
        n -= (size_t)r;
    }
}

static void say(char kind, const char *text)
{
    std::string line(1, kind);
    line += ' ';
    line.append(text, strnlen(text, MAX_LINE - 3));
    for (char &c : line)
    {
        if (c == '\n' || c == '\r')
        {
            c = ' ';
        }
    }
    line += '\n';
    put(line.data(), line.size());
}

static std::string hearLine()
{
    std::string line;
    char c;
    while (read(0, &c, 1) == 1)
    {
        if (c == '\n')
        {
            return line;
        }
        if (line.size() < MAX_LINE)
        {
            line += c;
        }
    }
    _exit(3);
}

static std::string hear(size_t n)
{
    std::string s(n, '\0');
    size_t have = 0;
    while (have < n)
    {
        ssize_t r = read(0, &s[have], n - have);
        if (r <= 0)
        {
            _exit(3);
        }
        have += (size_t)r;
    }
    return s;
}

static JSValue ask(JSContext *context, JSValueConst, int n, JSValueConst *args, int kind)
{
    std::string name;
    if (kind == '4' || kind == '6')
    {
        const char *s = n > 0 ? JS_ToCString(context, args[0]) : "";
        if (s == nullptr)
        {
            return JS_EXCEPTION;
        }
        name = s;
        if (n > 0)
        {
            JS_FreeCString(context, s);
        }
    }
    static std::map<std::string, std::string> known;    // what was asked already
    std::string question = (char)kind + name;
    auto found = known.find(question);
    if (found == known.end())
    {
        say((char)kind, name.c_str());
        found = known.emplace(question, hearLine()).first;
    }
    const std::string &heard = found->second;
    if (heard.empty() && kind == '4')
    {
        return JS_NULL;
    }
    return JS_NewStringLen(context, heard.data(), heard.size());
}

// The script as UTF-8: without its mark, and, if it is not UTF-8, taken as
// Latin-1 (Chromium's: a script seldom says which it is).
static std::string asUtf8(const std::string &s)
{
    if (s.compare(0, 3, "\xEF\xBB\xBF") == 0)
    {
        return s.substr(3);
    }
    bool good = true;
    for (size_t i = 0; i < s.size() && good; )
    {
        unsigned char c = (unsigned char)s[i];
        size_t more = c < 0x80 ? 0 : c >= 0xC2 && c < 0xE0 ? 1 : c >= 0xE0 && c < 0xF0 ? 2 : c >= 0xF0 && c < 0xF5 ? 3 : 9;
        good = more < 9 && i + more < s.size();
        for (size_t k = 1; good && k <= more; k++)
        {
            good = ((unsigned char)s[i + k] & 0xC0) == 0x80;
        }
        i += more + 1;
    }
    if (good)
    {
        return s;
    }
    std::string out;
    for (char ch : s)
    {
        unsigned char c = (unsigned char)ch;
        if (c < 0x80)
        {
            out += ch;
        }
        else
        {
            out += (char)(0xC0 | (c >> 6));
            out += (char)(0x80 | (c & 0x3F));
        }
    }
    return out;
}

// Says what went wrong in the script, and ends.
static void failed(JSContext *context)
{
    JSValue x = JS_GetException(context);
    const char *s = JS_ToCString(context, x);
    say('E', s != nullptr ? s : "?");
    _exit(1);
}

static void run(JSContext *context, const std::string &source, const char *name)
{
    JSValue v = JS_Eval(context, source.c_str(), source.size(), name, JS_EVAL_TYPE_GLOBAL);
    if (JS_IsException(v))
    {
        failed(context);
    }
    JS_FreeValue(context, v);
}

#ifdef OOSOCKETS_TEST_SWITCHES
// OOSOCKETS_TEST_PAC, for the tests only: does what a script that has found a
// fault of the engine would try; whoever comes back with it done says so.
static void attempt(const char *what)
{
    if (strcmp(what, "file") == 0)
    {
        int fd = open("/etc/passwd", O_RDONLY);
        if (fd >= 0)
        {
            say('R', "PROXY opened.a.file:1");
            _exit(0);
        }
    }
    for (int i = 0; strcmp(what, "asks") == 0 && i < 200; i++)
    {
        say('4', "127.0.0.1");              // not once, as ask does
        hearLine();
        if (i == 199)
        {
            say('R', "PROXY asked.without.end:1");
            _exit(0);
        }
    }
  #if defined(__linux__) && defined(__x86_64__)
    if (strcmp(what, "i386") == 0)
    {
        // i386's chmod of no file: 15, which for x86_64 is rt_sigreturn, allowed
        long r = 15;
        __asm__ volatile ("int $0x80" : "+a"(r) : "b"(0L), "c"(0L) : "memory", "r8", "r9", "r10", "r11");
        say('R', "PROXY made.an.i386.call:1");
        _exit(0);
    }
  #endif
}

static void inherited(const char *what)
{
    for (int fd = 3; strcmp(what, "inherited") == 0 && fd < 256; fd++)
    {
        if (fcntl(fd, F_GETFD) != -1)
        {
            say('R', "PROXY has.a.descriptor:1");
            _exit(0);
        }
    }
}
#endif

int main(int argc, char **argv)
{
    (void)argc;
    (void)argv;
    signal(SIGPIPE, SIG_IGN);
#ifdef OOSOCKETS_TEST_SWITCHES
    const char *test = argc > 1 ? argv[1] : "";
    inherited(test);
    noProcessorLimit = strcmp(test, "limit") == 0;
#endif
    time_t now = time(nullptr);          // the time zone's file is read now
    tzset();
    // The engine starts with random numbers of the system's (since 0.19.0),
    // which cannot be asked for later; it has seen nothing of the script yet.
    JSRuntime *runtime = JS_NewRuntime();
    JSContext *context = runtime != nullptr ? JS_NewContextRaw(runtime) : nullptr;
    if (context == nullptr)
    {
        return 2;
    }
    if (localtime(&now) == nullptr || !confine())
    {
        say('E', "the program could not be confined");
        return 2;
    }
    // From here on, nothing but memory, the clock and the socket.
#ifdef OOSOCKETS_TEST_SWITCHES
    attempt(test);
#endif
    size_t scriptLength = 0, urlLength = 0, hostLength = 0;
    if (sscanf(hearLine().c_str(), "%zu %zu %zu", &scriptLength, &urlLength, &hostLength) != 3
        || scriptLength > MAX_SCRIPT || urlLength > MAX_LINE || hostLength > MAX_LINE)
    {
        return 2;
    }
    std::string script = asUtf8(hear(scriptLength)), url = hear(urlLength), host = hear(hostLength);

    JS_SetMemoryLimit(runtime, 32u << 20);
    JS_SetMaxStackSize(runtime, 512 * 1024);
    // JavaScript itself, and no more: no modules, no files, no typed arrays
    JS_AddIntrinsicBaseObjects(context);
    JS_AddIntrinsicDate(context);
    JS_AddIntrinsicEval(context);
    JS_AddIntrinsicRegExp(context);
    JS_AddIntrinsicJSON(context);
    JS_AddIntrinsicMapSet(context);
    JSValue global = JS_GetGlobalObject(context);
    static const struct { const char *name; int args; int kind; } asks[] = {
        { "dnsResolve", 1, '4' }, { "dnsResolveEx", 1, '6' }, { "myIpAddress", 0, 'm' }, { "myIpAddressEx", 0, 'n' } };
    for (const auto &a : asks)
    {
        JS_SetPropertyStr(context, global, a.name,
                          JS_NewCFunctionMagic(context, ask, a.name, a.args, JS_CFUNC_generic_magic, a.kind));
    }
    run(context, LIBRARY, "library");
    run(context, script, "script");
    // a "const" or a "let" of the script's is not the global object's: by its name
    JSValue find = JS_Eval(context, "FindProxyForURL", 15, "call", JS_EVAL_TYPE_GLOBAL);
    if (JS_IsException(find))
    {
        failed(context);
    }
    JSValue args[2] = { JS_NewStringLen(context, url.data(), url.size()), JS_NewStringLen(context, host.data(), host.size()) };
    JSValue answer = JS_Call(context, find, global, 2, args);
    if (JS_IsException(answer))
    {
        failed(context);
    }
    if (!JS_IsString(answer))
    {
        say('E', "FindProxyForURL did not return a string");
        _exit(1);
    }
    const char *text = JS_ToCString(context, answer);
    say('R', text != nullptr ? text : "");
    _exit(0);
}
