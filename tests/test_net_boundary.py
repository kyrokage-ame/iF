import ctypes, hashlib, os, random, socket, subprocess, sys, tempfile, threading
import brotli

lib = ctypes.CDLL(os.environ.get("IF_LIB", "libillca.so"))
fails = []
checks = 0

def check(name, cond):
    global checks
    checks += 1
    print(("ok  " if cond else "FAIL"), name)
    if not cond:
        fails.append(name)

def call_buf(name, data):
    f = getattr(lib, name)
    f.restype = ctypes.c_int
    f.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_size_t)]
    out = ctypes.c_void_p(); out_len = ctypes.c_size_t(0)
    buf = ctypes.create_string_buffer(data, max(len(data), 1))
    rc = f(buf, len(data), ctypes.byref(out), ctypes.byref(out_len))
    if rc != 0:
        return None
    return ctypes.string_at(out.value, out_len.value) if out_len.value else b""

random.seed(7)
samples = [
    b"", b"a", b"hello world " * 500, bytes(range(256)) * 40,
    bytes(random.randrange(256) for _ in range(5000)),
    b"<html><body>" + b"<p>Illca browser engine</p>" * 1000 + b"</body></html>",
    b"\x00" * 100000, os.urandom(50000),
    bytes(random.choice(b"abcdefghij ") for _ in range(50000)),
    b"The quick brown fox jumps over the lazy dog. " * 3000,
]
for sample in samples:
    enc = call_buf("if_compress_brotli", sample)
    check(f"brotli enc external {len(sample)}", enc is not None and brotli.decompress(enc) == sample)
    check(f"brotli enc own {len(sample)}", enc is not None and call_buf("if_brotli_decompress", enc) == sample)
    enc = call_buf("if_compress_zstd", sample)
    dec = subprocess.run(["zstd", "-q", "-d", "-c"], input=enc or b"", capture_output=True)
    check(f"zstd enc external {len(sample)}", enc is not None and dec.stdout == sample)
    check(f"zstd enc own {len(sample)}", enc is not None and call_buf("if_zstd_decompress", enc) == sample)
text = samples[9]
check("brotli text ratio", len(call_buf("if_compress_brotli", text)) < len(text) // 20)
check("zstd text ratio", len(call_buf("if_compress_zstd", text)) < len(text) // 20)
for sample in samples[2:5]:
    enc = subprocess.run(["zstd", "-q", "-c", "--check", "-3"], input=sample, capture_output=True).stdout
    check("zstd checksum frame decode", call_buf("if_zstd_decompress", enc) == sample)

for data in [b"", b"abc", os.urandom(500)]:
    out = ctypes.create_string_buffer(32)
    lib.if_sha3_256(data, len(data), out)
    check("sha3_256", out.raw == hashlib.sha3_256(data).digest())
    out = ctypes.create_string_buffer(200)
    lib.if_shake128(data, len(data), out, 200)
    check("shake128", out.raw == hashlib.shake_128(data).digest(200))
    out = ctypes.create_string_buffer(200)
    lib.if_shake256(data, len(data), out, 200)
    check("shake256", out.raw == hashlib.shake_256(data).digest(200))

for trial in range(10):
    ek = ctypes.create_string_buffer(1184); dk = ctypes.create_string_buffer(2400)
    ct = ctypes.create_string_buffer(1088); ss = ctypes.create_string_buffer(32); ss2 = ctypes.create_string_buffer(32)
    ok = (lib.if_mlkem768_keygen(ek, dk) == 0
          and lib.if_mlkem768_encaps(ek.raw, ct, ss) == 0
          and lib.if_mlkem768_decaps(dk.raw, ct.raw, ss2) == 0
          and ss.raw == ss2.raw)
    check(f"mlkem768 roundtrip {trial}", ok)
ek = ctypes.create_string_buffer(1184); dk = ctypes.create_string_buffer(2400)
lib.if_mlkem768_keygen_internal(b"\x01" * 32, b"\x02" * 32, ek, dk)
ct = ctypes.create_string_buffer(1088); ss = ctypes.create_string_buffer(32)
lib.if_mlkem768_encaps_internal(ek.raw, b"\x03" * 32, ct, ss)
bad = bytearray(ct.raw); bad[10] ^= 1
ss3 = ctypes.create_string_buffer(32)
lib.if_mlkem768_decaps(dk.raw, bytes(bad), ss3)
check("mlkem768 implicit rejection", ss3.raw == hashlib.shake_256(b"\x02" * 32 + bytes(bad)).digest(32))

lib.if_http_clear_cookies()
lib.if_http_store_cookie(b"example.com", True, b"/", b"strict=1; Secure; SameSite=Strict")
lib.if_http_store_cookie(b"example.com", True, b"/", b"lax=2; Secure; SameSite=Lax")
lib.if_http_store_cookie(b"example.com", True, b"/", b"none=3; Secure; SameSite=None")
lib.if_http_store_cookie(b"example.com", True, b"/", b"default=4; Secure")
lib.if_http_store_cookie_ctx(b"tracker.example", True, b"/", b"part=5; Secure; SameSite=None; Partitioned", b"news.example")
lib.if_http_store_cookie_ctx(b"tracker.example", True, b"/", b"part=6; Secure; SameSite=None; Partitioned", b"shop.example")
def cookie_header(host, top, top_https=True, is_https=True, top_level=True, method=b"GET"):
    out = ctypes.create_string_buffer(1024)
    rc = lib.if_http_cookie_header(host, b"/", is_https, top, top_https, top_level, method, out, 1024)
    return out.value if rc >= 0 else None
check("cookie same-site all", cookie_header(b"example.com", b"www.example.com") == b"strict=1; lax=2; none=3; default=4")
check("cookie cross-site subresource", cookie_header(b"example.com", b"other.example", top_level=False) == b"none=3")
check("cookie cross-site top GET lax", cookie_header(b"example.com", b"other.example") == b"lax=2; none=3; default=4")
check("cookie cross-site top POST explicit lax blocked, default allowed",
      cookie_header(b"example.com", b"other.example", method=b"POST") == b"none=3; default=4")
check("cookie schemeful same-site", cookie_header(b"example.com", b"example.com", top_https=False) == b"lax=2; none=3; default=4")
check("cookie partitioned matching top", cookie_header(b"tracker.example", b"www.news.example", top_level=False) == b"part=5")
check("cookie partitioned other top", cookie_header(b"tracker.example", b"shop.example", top_level=False) == b"part=6")
check("cookie partitioned unknown top", cookie_header(b"tracker.example", b"else.example", top_level=False) == b"")
before = lib.if_http_cookie_count()
lib.if_http_store_cookie(b"example.com", True, b"/", b"bad=1; Secure; Partitioned")
check("cookie partitioned requires samesite none", lib.if_http_cookie_count() == before)

for method, body, want in [(b"GET", 0, True), (b"PUT", 100, True), (b"DELETE", 10, True),
                           (b"POST", 100, False), (b"PATCH", 0, False), (b"CONNECT", 0, False)]:
    check(f"alt-svc should_try {method} body={body}",
          bool(lib.if_http_alt_svc_should_try(True, False, method, body)) == want)
check("alt-svc proxy boundary", not lib.if_http_alt_svc_should_try(True, True, b"GET", 0))
check("alt-svc http boundary", not lib.if_http_alt_svc_should_try(False, False, b"GET", 0))

out = ctypes.create_string_buffer(64); out_len = ctypes.c_size_t(0)
rc = lib.if_h2_priority_update_encode(3, b"u=1, i", 6, out, 64, ctypes.byref(out_len))
frame = out.raw[:out_len.value]
check("h2 priority_update frame", rc == 0 and frame[3] == 0x10 and frame[9:13] == b"\x00\x00\x00\x03")
sid = ctypes.c_uint32(0); prio = ctypes.create_string_buffer(64); prio_len = ctypes.c_size_t(0)
rc = lib.if_h2_priority_update_parse(frame[9:], len(frame) - 9, ctypes.byref(sid), prio, 64, ctypes.byref(prio_len))
check("h2 priority_update parse", rc == 0 and sid.value == 3 and prio.raw[:prio_len.value] == b"u=1, i")
check("h2 priority_update short rejected",
      lib.if_h2_priority_update_parse(b"\x00\x00", 2, ctypes.byref(sid), prio, 64, ctypes.byref(prio_len)) != 0)

class WsFrame(ctypes.Structure):
    _fields_ = [("fin", ctypes.c_bool), ("rsv", ctypes.c_uint8), ("opcode", ctypes.c_uint8),
                ("masked", ctypes.c_bool), ("mask_key", ctypes.c_uint8 * 4),
                ("payload_len", ctypes.c_uint64), ("header_len", ctypes.c_size_t)]
out = ctypes.create_string_buffer(256); out_len = ctypes.c_size_t(0)
rc = lib.if_ws_frame_encode(1, True, b"hello", 5, b"\x01\x02\x03\x04", out, 256, ctypes.byref(out_len))
frame = WsFrame()
rc2 = lib.if_ws_frame_parse(out.raw, out_len.value, ctypes.byref(frame))
payload = ctypes.create_string_buffer(64); plen = ctypes.c_size_t(0); consumed = ctypes.c_size_t(0)
rc3 = lib.if_ws_frame_payload(out.raw, out_len.value, ctypes.byref(frame), payload, 64, ctypes.byref(plen), ctypes.byref(consumed))
check("ws masked frame roundtrip", rc == 0 and rc2 == 0 and rc3 == 0 and payload.raw[:plen.value] == b"hello")
check("ws rsv rejected", lib.if_ws_frame_parse(b"\xc1\x00", 2, ctypes.byref(frame)) != 0)
check("ws nonminimal length rejected", lib.if_ws_frame_parse(b"\x81\x7e\x00\x05hello", 9, ctypes.byref(frame)) != 0)
check("ws utf8 invalid", not lib.if_ws_utf8_valid(b"\xff\xfe", 2))

for value in [0, 63, 64, 16383, 16384, 1073741823, 1073741824, 4611686018427387903]:
    out = ctypes.create_string_buffer(8); out_len = ctypes.c_size_t(0)
    rc = lib.if_quic_varint_encode(ctypes.c_uint64(value), out, 8, ctypes.byref(out_len))
    got = ctypes.c_uint64(0); consumed = ctypes.c_size_t(0)
    rc2 = lib.if_quic_varint_decode(out.raw, out_len.value, ctypes.byref(got), ctypes.byref(consumed))
    check(f"quic varint {value}", rc == 0 and rc2 == 0 and got.value == value and consumed.value == out_len.value)
out = ctypes.create_string_buffer(64); out_len = ctypes.c_size_t(0)
rc = lib.if_quic_version_negotiation_encode(b"\x01\x02\x03\x04", 4, b"\x05\x06", 2, out, 64, ctypes.byref(out_len))
vn = out.raw[:out_len.value]
check("quic version negotiation", rc == 0 and vn[0] & 0x80 and vn[1:5] == b"\x00\x00\x00\x00")

class TlsOptions(ctypes.Structure):
    _fields_ = [("hostname", ctypes.c_char_p), ("alpn", ctypes.c_char_p), ("ca_der", ctypes.c_char_p),
                ("ca_der_len", ctypes.c_size_t), ("ca_pem", ctypes.c_char_p), ("ca_pem_len", ctypes.c_size_t),
                ("now_unix", ctypes.c_int64), ("timeout_ms", ctypes.c_int), ("flags", ctypes.c_uint32)]

tmp = tempfile.mkdtemp()
subprocess.run(["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256",
                "-keyout", tmp + "/key.pem", "-out", tmp + "/cert.pem", "-days", "3650", "-nodes",
                "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost"],
               check=True, capture_output=True)
subprocess.run(["openssl", "x509", "-in", tmp + "/cert.pem", "-outform", "DER", "-out", tmp + "/cert.der"],
               check=True, capture_output=True)
subprocess.run(["openssl", "ec", "-in", tmp + "/key.pem", "-outform", "DER", "-out", tmp + "/key.der"],
               check=True, capture_output=True)
cert = open(tmp + "/cert.der", "rb").read()
key = open(tmp + "/key.der", "rb").read()[7:39]

def tls_echo(name, client_flags, server_flags):
    client_sock, server_sock = socket.socketpair()
    client_fd = client_sock.detach(); server_fd = server_sock.detach()
    result = {}
    def server():
        conn = ctypes.c_void_p(0); err = ctypes.create_string_buffer(256)
        rc = lib.if_tls_server_accept_fd(server_fd, cert, len(cert), key, b"http/1.1",
                                              None, 0, None, None, 0, server_flags,
                                              ctypes.byref(conn), err, 256)
        result["server_rc"] = rc; result["server_err"] = err.value
        if rc == 0:
            buf = ctypes.create_string_buffer(64)
            n = lib.if_tls_read(conn, buf, 64)
            result["server_got"] = buf.raw[:n] if n > 0 else b""
            lib.if_tls_write(conn, b"pong", 4)
            lib.if_tls_close(conn)
    thread = threading.Thread(target=server, daemon=True)
    thread.start()
    opts = TlsOptions(b"localhost", b"http/1.1", cert, len(cert), None, 0, 0, 5000,
                      4 | 32 | client_flags)
    conn = ctypes.c_void_p(0); err = ctypes.create_string_buffer(256)
    rc = lib.if_tls_connect_fd(client_fd, ctypes.byref(opts), ctypes.byref(conn), err, 256)
    got = b""
    if rc == 0:
        lib.if_tls_write(conn, b"ping", 4)
        buf = ctypes.create_string_buffer(64)
        n = lib.if_tls_read(conn, buf, 64)
        got = buf.raw[:n] if n > 0 else b""
        lib.if_tls_close(conn)
    thread.join(timeout=10)
    check(f"tls {name}", rc == 0 and result.get("server_rc") == 0
          and result.get("server_got") == b"ping" and got == b"pong")

tls_echo("x25519mlkem768 hybrid", 0, 0)
tls_echo("mlkem hrr", 1024, 4)
tls_echo("x25519 only", 512, 0)
tls_echo("p256 hrr", 512, 1)

print(f"checks={checks} fails={len(fails)}")
sys.exit(1 if fails else 0)
