# Full iF C ABI (v0.1a1) via ctypes. Set IFCORE_LIB to libifcore.so.
import ctypes, os, sys
_default = 'libifcore.dylib' if sys.platform == 'darwin' else 'ifcore.dll' if sys.platform.startswith('win') else 'libifcore.so'
_lib_path = os.environ.get('IFCORE_LIB', _default)
if not _lib_path:
    raise RuntimeError('IFCORE_LIB is set but empty')
_lib = ctypes.CDLL(_lib_path)

class PartInfo(ctypes.Structure):
    _fields_ = [('size', ctypes.c_uint32), ('name', ctypes.c_char_p),
                ('version', ctypes.c_uint32)]

_U32, _I, _U64, _S, _V = (ctypes.c_uint32, ctypes.c_int, ctypes.c_uint64,
                          ctypes.c_char_p, None)
for _n, _r, _a in [
    ('illca_version', _U32, []), ('illca_info', PartInfo, []),
    ('fin_version', _U32, []), ('fin_info', PartInfo, []),
    ('if_version', _U32, []), ('if_version_string', _S, []),
    ('if_error_string', _S, [_I]), ('if_init', _I, []),
    ('if_deinit', _V, []), ('if_is_initialized', _I, []),
    ('if_part_count', _U32, []), ('if_part_name', _S, [_U32]),
    ('if_select_parts', _U32, [_U32]), ('if_selected_parts', _U32, []),
    ('if_template_register', _I, [_S]),
    ('if_registered_part_count', _U32, []),
    ('if_cache_record', _V, [_I]), ('if_cache_hits', _U64, []),
    ('if_cache_misses', _U64, []), ('if_set_jit', _V, [_I]),
    ('if_get_jit', _I, []), ('if_set_memory_limit_mb', _V, [_U32]),
    ('if_get_memory_limit_mb', _U32, []),
    ('if_set_cache_limit_mb', _V, [_U32]),
    ('if_get_cache_limit_mb', _U32, []), ('if_set_tor', _V, [_I]),
    ('if_get_tor', _I, []), ('if_part_info_size', _U32, []),
    ('if_template_answer', _I, []), ('if_template_name', _S, []),
    ('if_template_version', _S, []),
    ('if_template_version_code', _U32, []),
    ('if_template_info', PartInfo, []),
    ('if_template_capabilities', _U32, []),
    ('if_template_init', _I, []), ('if_template_deinit', _V, []),
    ('if_template_is_initialized', _I, []),
    ('if_template_init_count', _U32, []),
    ('if_template_last_error', _I, []),
    ('if_template_set_jit', _V, [_I]), ('if_template_get_jit', _I, []),
    ('if_template_set_memory_limit_mb', _V, [_U32]),
    ('if_template_get_memory_limit_mb', _U32, []),
    ('if_template_set_cache_limit_mb', _V, [_U32]),
    ('if_template_get_cache_limit_mb', _U32, []),
    ('if_template_set_tor', _V, [_I]), ('if_template_get_tor', _I, []),
    ('if_template_eval', _I, [_S]),
    ('if_template_eval_into', _I, [_S, ctypes.c_char_p, ctypes.c_size_t]),
    ('if_template_render', _I, [_S, _U32, _U32]),
]:
    _f = getattr(_lib, _n)  # missing symbol = stale lib: fail at import
    _f.restype = _r
    _f.argtypes = _a

if _lib.if_part_info_size() != ctypes.sizeof(PartInfo):
    raise RuntimeError('if_part_info layout mismatch: lib size %r, '
                       'binding size %r' % (_lib.if_part_info_size(),
                                            ctypes.sizeof(PartInfo)))

def _info(fn):
    v = fn()
    if v.size != ctypes.sizeof(PartInfo) or \
            _lib.if_part_info_size() != ctypes.sizeof(PartInfo):
        raise RuntimeError('if_part_info layout mismatch: lib size %r, '
                           'binding size %r' % (v.size,
                                                ctypes.sizeof(PartInfo)))
    if not v.name:
        raise RuntimeError('if_part_info name is NULL (stale library?)')
    return (v.name.decode(), v.version)

def illca_version(): return _lib.illca_version()
def fin_version(): return _lib.fin_version()
def illca_info(): return _info(_lib.illca_info)
def fin_info(): return _info(_lib.fin_info)
def template_info(): return _info(_lib.if_template_info)
def template_answer(): return _lib.if_template_answer()
def version_string():
    v = _lib.if_version_string()
    if not v:
        raise RuntimeError('if_version_string returned NULL')
    return v.decode()
def error_string(code):
    # ctypes wraps out-of-range ints instead of refusing them.
    if isinstance(code, bool) or not isinstance(code, int) \
            or not -2147483648 <= code <= 2147483647:
        raise ValueError('error code out of int32 range: %r' % (code,))
    v = _lib.if_error_string(code)
    if not v:
        raise RuntimeError('if_error_string returned NULL')
    return v.decode()
def part_name(i):
    if isinstance(i, bool) or not isinstance(i, int) \
            or not 0 <= i <= 4294967295:
        raise ValueError('part index out of uint32 range: %r' % (i,))
    v = _lib.if_part_name(i)
    return v.decode() if v else None
def template_eval_into(script, size=256):
    # Returns (code, bytes). Negative code = abi error; a return value
    # >= buffer size means "needed that many bytes", so retry bigger.
    if isinstance(size, bool) or not isinstance(size, int) \
            or not 1 <= size <= 16777216:
        raise ValueError('buffer size out of range: %r' % (size,))
    data = script.encode() if isinstance(script, str) else script
    if not isinstance(data, (bytes, bytearray)) or b'\x00' in data:
        # A NUL would silently truncate the script at the C string.
        raise ValueError('script must be str/bytes without NUL')
    while True:
        buf = ctypes.create_string_buffer(size)
        code = _lib.if_template_eval_into(bytes(data), buf, size)
        if code < 0 or code < size:
            return (code, buf.value if code >= 0 else b'')
        size = code + 1
        if size > 16777216:
            raise RuntimeError('eval result over 16MB cap')
