#!/usr/bin/env python3
"""Third probe for P.O.'s macOS 15 Intel (15/12/2026; Rony's C).

Probe 2 (14/12) showed that on his Mac a socket on every address that takes
IPv4 and IPv6 (IPv6, IPV6_V6ONLY 0) gets a datagram sent to a loopback alias
that some software adds (127.145.32.123 that day), but that its answer, sent
from the alias with IPV6_PKTINFO and a mapped address (::ffff:a.b.c.d), as
ooSockets sends it, is lost; that a socket on every address of IPv4 only,
which chooses no source, answers. This says what made the alias, and how
each way of answering fares, without ooSockets: plain sockets, Python's
standard library only.

  A  IPv6 socket on every address taking IPv4, answers choosing no source
  F  the same, answers with IPV6_PKTINFO ::ffff:<alias> (ooSockets' way now)
  D  IPv4 socket on every address, answers choosing no source
  E  the same, answers with IP_PKTINFO <alias> (the way of the fix, Rony's B)
  E' as E, but the client is on 127.0.0.1 (does the chosen source hold?)

The client is not connected, so it takes an answer from any address and
says which. For each: where the question came to, where the answer came
from, or why there was none (an error of sendmsg is shown).

  python3 probe3.py > probe3.txt 2>&1
"""
import os, platform, select, socket, struct, subprocess, sys, time

DARWIN = sys.platform == "darwin"
# The constants, from the system's headers (macOS: netinet/in.h,
# netinet6/in6.h with __APPLE_USE_RFC_3542), where Python has not them.
IP_PKTINFO = getattr(socket, "IP_PKTINFO", 26 if DARWIN else 8)
IP_RECVPKTINFO = getattr(socket, "IP_RECVPKTINFO", 26 if DARWIN else 8)
IPV6_PKTINFO = getattr(socket, "IPV6_PKTINFO", 46 if DARWIN else 50)
IPV6_RECVPKTINFO = getattr(socket, "IPV6_RECVPKTINFO", 61 if DARWIN else 49)
IPV6_V6ONLY = getattr(socket, "IPV6_V6ONLY", 27 if DARWIN else 26)
WAIT = 3


def run(title, command):
    print("----", title)
    print("$", command)
    try:
        r = subprocess.run(command, shell=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60)
        print(r.stdout.decode("utf-8", "replace").rstrip())
    except Exception as e:
        print("(could not run:", e, ")")
    print()


def aliases():
    """The IPv4 addresses of lo0 (lo on Linux), 127.0.0.1 first."""
    found = ["127.0.0.1"]
    try:
        out = subprocess.run("ifconfig lo0 2>/dev/null || ip -4 addr show lo", shell=True,
                             stdout=subprocess.PIPE).stdout.decode()
    except Exception:
        return found
    for line in out.splitlines():
        words = line.split()
        if len(words) >= 2 and words[0] == "inet":
            a = words[1].split("/")[0]
            if a not in found:
                found.append(a)
    return found


def mapped(a):
    return socket.inet_pton(socket.AF_INET6, "::ffff:" + a)


def server(kind):
    """A socket on every address: "dual" (IPv6 taking IPv4) or "four"."""
    if kind == "dual":
        s = socket.socket(socket.AF_INET6, socket.SOCK_DGRAM)
        s.setsockopt(socket.IPPROTO_IPV6, IPV6_V6ONLY, 0)
        s.setsockopt(socket.IPPROTO_IPV6, IPV6_RECVPKTINFO, 1)
        s.bind(("::", 0))
    else:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.setsockopt(socket.IPPROTO_IP, IP_RECVPKTINFO, 1)
        s.bind(("0.0.0.0", 0))
    return s


def shown(addr):
    a = addr[0]
    return a[7:] if a.startswith("::ffff:") else a


def destination(ancillary):
    for level, kind, data in ancillary:
        if level == socket.IPPROTO_IP and kind == IP_PKTINFO and len(data) >= 12:
            return socket.inet_ntop(socket.AF_INET, data[8:12])        # ipi_addr
        if level == socket.IPPROTO_IPV6 and kind == IPV6_PKTINFO and len(data) >= 16:
            a = socket.inet_ntop(socket.AF_INET6, data[:16])
            return a[7:] if a.startswith("::ffff:") else a
    return "?"


def case(alias, kind, how, client_on=None):
    try:
        srv = server(kind)
    except OSError as e:
        return "no such socket here: %s (errno %d)" % (e.strerror, e.errno)
    port = srv.getsockname()[1]
    c = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        if client_on:
            c.bind((client_on, 0))
        c.sendto(b"question", (alias, port))
        if not select.select([srv], [], [], WAIT)[0]:
            return "nothing came"
        data, anc, flags, peer = srv.recvmsg(2048, socket.CMSG_SPACE(64))
        out = "from %s to %s" % (shown(peer), destination(anc))
        note = ""
        try:
            if how == "none":
                srv.sendto(b"answer", peer)
            elif how == "pktinfo6":                         # ooSockets' way now
                info = struct.pack("16sI", mapped(alias), 0)
                srv.sendmsg([b"answer"], [(socket.IPPROTO_IPV6, IPV6_PKTINFO, info)], 0, peer)
            else:                                           # IP_PKTINFO, ipi_spec_dst
                info = struct.pack("I4s4s", 0, socket.inet_aton(alias), b"\0\0\0\0")
                srv.sendmsg([b"answer"], [(socket.IPPROTO_IP, IP_PKTINFO, info)], 0, peer)
        except OSError as e:
            return out + "; sendmsg failed: %s (errno %d)" % (e.strerror, e.errno)
        if not select.select([c], [], [], WAIT)[0]:
            return out + "; no answer at all"
        data, back = c.recvfrom(2048)
        return out + "; answer from %s" % back[0]
    except OSError as e:
        return "error: %s (errno %d)" % (e.strerror, e.errno)
    finally:
        c.close()
        srv.close()


def main():
    print("probe 3 of 15/12/2026:", time.strftime("%Y%m%d %H:%M:%S"), "on", socket.gethostname())
    print(platform.platform(), platform.machine(), "Python", platform.python_version())
    print()
    run("macOS", "sw_vers")
    run("the application firewall", "/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate"
        " --getblockall --getstealthmode --getallowsigned --getallowsignedapp")
    run("lo0", "ifconfig -v lo0 2>/dev/null || ip addr show lo")
    run("routes to 127/8", "netstat -rn -f inet 2>/dev/null | grep -E '^(Destination|127)' || ip route show table local")
    run("network extensions (content filters, VPNs, proxies)", "systemextensionsctl list")
    run("VPN and other network services", "scutil --nc list")
    run("network services' proxies", "scutil --proxy")
    run("kernel extensions not Apple's", "kextstat 2>/dev/null | grep -v com.apple")
    others = [a for a in aliases() if a != "127.0.0.1"]
    for a in others:
        run("who has %s open" % a, "lsof -nP -i @%s 2>/dev/null | head -20" % a)
    run("processes whose name says filter, VPN, proxy, firewall, security",
        "ps -axo pid,user,comm | grep -iE 'filter|vpn|proxy|firewall|snitch|lulu|secur|protect|guard|shield|defend' | grep -v grep")
    for a in ["127.0.0.1"] + others:
        print("==", a)
        print("  A.  every address, IPv4 and IPv6, no source:   ", case(a, "dual", "none"))
        print("  F.  every address, IPv4 and IPv6, IPV6_PKTINFO:", case(a, "dual", "pktinfo6"))
        print("  D.  every address, IPv4 only, no source:       ", case(a, "four", "none"))
        print("  E.  every address, IPv4 only, IP_PKTINFO:      ", case(a, "four", "pktinfo4"))
        print("  E'. as E, the client on 127.0.0.1:             ", case(a, "four", "pktinfo4", "127.0.0.1"))
        print("  F'. as F, the client on 127.0.0.1:             ", case(a, "dual", "pktinfo6", "127.0.0.1"))
    if not others:
        print("(lo0 has no address but 127.0.0.1 now: nothing to try on an alias)")


if __name__ == "__main__":
    main()
