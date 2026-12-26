"""client.py h1|h2 HOST:PORT [tls] [auth=user:password]

Opens a UDP tunnel (RFC 9298) through the HTTP proxy at HOST:PORT to an echo
server of this same process, on 127.0.0.1, and says what the proxy answers and
which sizes of datagram come back. h1: Upgrade: connect-udp (3.2); h2:
extended CONNECT (3.4). Datagrams go in capsules (RFC 9297)."""
import base64, socket, ssl, sys, threading

SIZES = [1, 1200, 1472, 9000, 65000]


def echo():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))

    def run():
        while True:
            d, a = s.recvfrom(70000)
            s.sendto(d.upper(), a)
    threading.Thread(target=run, daemon=True).start()
    return s.getsockname()[1]


def vi(n):
    if n < 64:
        return bytes([n])
    if n < 16384:
        return (n | 0x4000).to_bytes(2, "big")
    return (n | 0x80000000).to_bytes(4, "big")


def rvi(b, i):
    if i >= len(b):
        return None
    n = 1 << (b[i] >> 6)
    if i + n > len(b):
        return None
    return int.from_bytes(b[i:i + n], "big") & ((1 << (8 * n - 2)) - 1), i + n


def capsule(p):                      # DATAGRAM, context 0
    return vi(0) + vi(len(p) + 1) + b"\0" + p


def capsules(b):
    out, i = [], 0
    while True:
        r = rvi(b, i)
        if not r:
            break
        t, j = r
        r = rvi(b, j)
        if not r:
            break
        n, j = r
        if j + n > len(b):
            break
        out.append((t, b[j:j + n]))
        i = j + n
    return out, b[i:]


def exchange(send, recv):
    got = []
    for n in SIZES:
        p = (b"abcdefgh" * (n // 8 + 1))[:n]
        send(capsule(p))
        r = recv()
        got.append("%d %s" % (n, "ok" if r == p.upper() else "nothing" if r is None else "WRONG (%d bytes%s)" % (len(r), ", its start" if p.upper().startswith(r) else "")))
        if r is None:
            break
    print("  datagrams:", ", ".join(got))


def h1(s, where, path, auth):
    a = "Proxy-Authorization: Basic %s\r\n" % auth if auth else ""
    s.sendall(("GET %s HTTP/1.1\r\nHost: %s\r\nConnection: Upgrade\r\nUpgrade: connect-udp\r\n"
               "Capsule-Protocol: ?1\r\n%s\r\n" % (path, where, a)).encode())
    b = b""
    try:
        while b"\r\n\r\n" not in b:
            d = s.recv(65536)
            if not d:
                break
            b += d
    except TimeoutError:
        pass
    head, _, rest = b.partition(b"\r\n\r\n")
    lines = head.decode("latin1").split("\r\n")
    show = [x for x in lines[1:] if x.lower().startswith(("upgrade", "capsule", "proxy-status", "connection"))]
    print("  answer:", " | ".join(lines[:1] + show) if b else "nothing")
    if b" 101" not in head[:14] and not ("any" in sys.argv and b" 200" in head[:14]):
        return
    box = [rest]

    def recv():
        try:
            while True:
                cs, box[0] = capsules(box[0])
                for t, v in cs:
                    if t == 0:
                        return v[1:]
                d = s.recv(65536)
                if not d:
                    return None
                box[0] += d
        except (TimeoutError, OSError):
            return None
    exchange(s.sendall, recv)


def h2(s, where, path, auth, tls):
    import h2.config, h2.connection, h2.events
    c = h2.connection.H2Connection(h2.config.H2Configuration(
        client_side=True, header_encoding="utf-8", validate_outbound_headers=False,
        normalize_outbound_headers=False))
    c.initiate_connection()
    c.increment_flow_control_window(1 << 24)
    s.sendall(c.data_to_send())
    st = {"set": None, "buf": b"", "hdr": None, "end": None}

    def pump():
        try:
            d = s.recv(65536)
        except (TimeoutError, OSError):
            return False
        if not d:
            st["end"] = "closed"
            return False
        for e in c.receive_data(d):
            if isinstance(e, h2.events.RemoteSettingsChanged):
                x = e.changed_settings.get(8)
                st["set"] = x.new_value if x else (st["set"] or 0)
            elif isinstance(e, h2.events.ResponseReceived):
                st["hdr"] = dict(e.headers)
            elif isinstance(e, h2.events.DataReceived):
                st["buf"] += e.data
                c.acknowledge_received_data(e.flow_controlled_length, e.stream_id)
            elif isinstance(e, (h2.events.StreamReset, h2.events.ConnectionTerminated)):
                st["end"] = str(e)[:90]
        s.sendall(c.data_to_send())
        return True
    while st["set"] is None and pump():
        pass
    print("  SETTINGS_ENABLE_CONNECT_PROTOCOL:", st["set"])
    i = c.get_next_available_stream_id()
    hs = [(":method", "CONNECT"), (":protocol", "connect-udp"), (":scheme", "https" if tls else "http"),
          (":path", path), (":authority", where), ("capsule-protocol", "?1")]
    if auth:
        hs.append(("proxy-authorization", "Basic " + auth))
    c.send_headers(i, hs)
    s.sendall(c.data_to_send())
    while st["hdr"] is None and st["end"] is None and pump():
        pass
    h = st["hdr"]
    print("  answer:", h and {k: v for k, v in h.items() if k in (":status", "capsule-protocol", "proxy-status")}, st["end"] or "")
    if not h or h[":status"][0] != "2":
        return

    def send(b):
        while b:
            n = min(len(b), c.local_flow_control_window(i), c.max_outbound_frame_size)
            if n <= 0:
                if not pump():
                    return
                continue
            c.send_data(i, b[:n])
            b = b[n:]
            s.sendall(c.data_to_send())

    def recv():
        while True:
            cs, st["buf"] = capsules(st["buf"])
            for t, v in cs:
                if t == 0:
                    return v[1:]
            if st["end"] or not pump():
                return None
    exchange(send, recv)


def main():
    ver, where = sys.argv[1:3]
    tls = "tls" in sys.argv
    auth = next((x[5:] for x in sys.argv if x.startswith("auth=")), None)
    auth = base64.b64encode(auth.encode()).decode() if auth else None
    host, port = where.rsplit(":", 1)
    path = "/.well-known/masque/udp/127.0.0.1/%d/" % echo()
    s = socket.create_connection((host, int(port)), 5)
    s.settimeout(3)
    if tls:                          # a local test proxy with its own certificate
        c = ssl.create_default_context()
        c.check_hostname = False
        c.verify_mode = ssl.CERT_NONE
        c.set_alpn_protocols(["h2" if ver == "h2" else "http/1.1"])
        s = c.wrap_socket(s, server_hostname="localhost")
        print("  ALPN:", s.selected_alpn_protocol())
    if ver == "h1":
        h1(s, where, path, auth)
    else:
        h2(s, where, path, auth, tls)


try:
    main()
except Exception as e:
    print("  FAILED:", type(e).__name__, e)
