import ctypes, os, random, subprocess, sys
import brotli
lib = ctypes.CDLL(os.environ.get("IF_LIB", "libillca.so"))
for name in ("if_brotli_decompress", "if_zstd_decompress"):
    f = getattr(lib, name)
    f.restype = ctypes.c_int
    f.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_size_t)]
def decompress(name, data):
    out = ctypes.c_void_p(); out_len = ctypes.c_size_t(0)
    buf = ctypes.create_string_buffer(data, max(len(data), 1))
    rc = getattr(lib, name)(buf, len(data), ctypes.byref(out), ctypes.byref(out_len))
    if rc != 0:
        return None
    return ctypes.string_at(out.value, out_len.value) if out_len.value else b""
random.seed(42)
samples = [b"", b"a", b"hello world " * 500, bytes(range(256)) * 40,
           bytes(random.randrange(256) for _ in range(5000)),
           b"<html><body>" + b"<p>Illca</p>" * 1000 + b"</body></html>",
           b"\x00" * 100000, os.urandom(200000),
           bytes(random.choice(b"abcdefghij ") for _ in range(50000))]
fails = 0; checks = 0
for sample in samples:
    for quality in (0, 1, 5, 9, 11):
        for lgwin in (10, 22):
            enc = brotli.compress(sample, quality=quality, lgwin=lgwin)
            checks += 1
            if decompress("if_brotli_decompress", enc) != sample:
                fails += 1; print("FAIL brotli", len(sample), quality, lgwin)
    for level in (1, 3, 19):
        for extra in ([], ["--no-check"], ["--single-thread"]):
            enc = subprocess.run(["zstd", "-q", "-c", f"-{level}"] + extra, input=sample, capture_output=True).stdout
            checks += 1
            if decompress("if_zstd_decompress", enc) != sample:
                fails += 1; print("FAIL zstd", len(sample), level, extra)
enc = subprocess.run(["zstd", "-q", "-c", "-3"], input=b"first", capture_output=True).stdout
enc += subprocess.run(["zstd", "-q", "-c", "-3"], input=b"second", capture_output=True).stdout
checks += 1
if decompress("if_zstd_decompress", enc) != b"firstsecond":
    fails += 1; print("FAIL zstd multi-frame")
for name, bad in (("if_brotli_decompress", b"\xff\xff\xff"), ("if_zstd_decompress", b"\x28\xb5\x2f\xfd\xff")):
    checks += 1
    if decompress(name, bad) is not None:
        fails += 1; print("FAIL invalid accepted", name)
print(f"checks={checks} fails={fails}")
sys.exit(1 if fails else 0)
