# Writes N URLs at random, one a line, made of the pieces programs disagree on.
import random, sys
random.seed(int(sys.argv[2])); R = random.choice
hosts = ["h.example", "H.Example", "127.0.0.1", "127.1", "0x7f.1", "010.0.0.1", "1.2.3.4.", "2130706433", "256.1.1.1", "a..b", "h.example.",
         "[::1]", "[::ffff:1.2.3.4]", "[1:2:3:4:5:6:7:8]", "[::1", "::1", "[1::2::3]", "m\u00fcller.example", "\uff11\uff12\uff17.0.0.1", "h%2eexample",
         "h_x.example", "a b", "1e3", "0x", "08", "a.0x1f", "e.vil", "", "\u2100.example", "h\u3002example", "[v1.a]", "a.1b", "1", "-h.example"]
bits = ["/", "\\", "@", ":", "?", "#", "//", ";", "%2f", "%40", "%", " ", "a", "u:p@", "80", ":80", ":0", ":65536", ":0443", ".", "..", "/../", "|",
        "&", "=", "\u00e9", "[", "]", "\t", "evil.example"]
for _ in range(int(sys.argv[1])):
    s = R(["http", "https", "HTTP", "ws"]) + R([":", "://", "://", "://", "://", "://", ":///", ":/"])
    for _ in range(R([0, 0, 1, 2])): s += R(bits)
    s += R(hosts)
    for _ in range(R([0, 1, 2, 3])): s += R(bits)
    print(s)
