#!/usr/bin/env python3
"""Binding real-toolchain verification plan (nothing is run).

`ifcm bindings` generates 45 binding files and builds libifcore
plus JNI/NIF/N-API/OCaml/R glue. Declaration counts are checked
mechanically here; actually compiling and calling each binding
with its real toolchain is a verification-phase step. This
script prints, per language, the exact check to run then and
the known ABI risks to confirm, and verifies the generated
files still declare the full ABI. It executes no toolchain,
loads no library, and produces no pass claim.
"""
import os
import pathlib
import re
import stat
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
BIND = ROOT / "iF" / "bindings"

# language, binding file, declaration token (None = subset by
# design), toolchain check to run in the verification phase,
# known risk that check must settle.
ROWS = [
    ("C/C++", "ifcore.h", None,
     "cc -I iF/bindings probe.c -L dist -lifcore && ./a.out",
     "PartInfo by-value layout; size field check"),
    ("Python", "ifcore.py", None,
     "IFCORE_LIB=dist/libifcore.so python3 -c 'import ifcore; print(ifcore.illca_info())'",
     "ctypes struct layout on 32-bit; import-time layout "
     "check and NULL-name refusal"),
    ("Ruby", "ifcore.rb", "extern ",
     "IFCORE_LIB=dist/libifcore.so ruby -r ./ifcore -e 'p IFCore.illca_info'",
     "eval_into uses 'unsigned long' for size_t: LLP64 Windows "
     "mismatch; checked-string wrappers and NULL version"),
    ("Perl", "ifcore.pl", "->attach(",
     "perl -I. -Mifcore -e 'print ifcore::illca_version()'",
     "FFI::Platypus Record layout for PartInfo"),
    ("Haskell", "IFCore.hs", "foreign import",
     "ghc -I. probe.hs -L dist -lifcore && ./probe",
     "wrapper out-parameter declarations"),
    ("Dart", "ifcore.dart", "lookupFunction",
     "dart run probe.dart (IFCORE_LIB=dist/libifcore.so)",
     "wrapper lookup signatures; load-time sizeOf layout check"),
    ("Java/JNI", "IFCore.java", "native ",
     "javac IFCore.java && java -Djava.library.path=dist Probe",
     "hand-written JNINativeInterface vtable indices; "
     "modified-UTF-8/CESU decode and malloc-owned buffers"),
    ("Kotlin/JNI", "IFCore.kt", "external fun",
     "kotlinc IFCore.kt Probe.kt -include-runtime -d probe.jar && java -Djava.library.path=dist -jar probe.jar",
     "same JNI glue as Java"),
    ("Scala/JNI", "IFCore.scala", "@native def",
     "scalac IFCore.scala Probe.scala && scala -Djava.library.path=dist Probe",
     "Java_IFCore_00024_* export names"),
    ("Erlang NIF", "ifcore.erl", "nif_error",
     "erlc ifcore.erl && erl -noshell -eval 'io:format(\"~p~n\",[ifcore:illca_info()]), halt()'",
     "hand-written ErlNifEntry (NIF 2.16) layout; reload "
     "is refused, not answered ok"),
    ("Elixir NIF", "ifcore.ex", "nif_error",
     "elixir -e 'Code.require_file(\"ifcore.ex\"); IO.inspect(IFCore.illca_info())'",
     "same NIF entry, Elixir module name"),
    ("Node N-API", "ifcore.js", None,
     "IFCORE_NODE=dist/ifcore.node node -e 'console.log(require(\"./ifcore\").illcaInfo())'",
     "hand-written N-API function table use; exact arity, "
     "PartInfo refusal, no NULL property values"),
    ("OCaml", "ifcore.ml", "external ",
     "ocamlopt ifcore.ml dist/ifcore_ocaml_stub.o -cclib -lifcore -o probe && ./probe",
     "tagged-int / GC root handling in stub"),
    ("R", "ifcore.R", ".Call(",
     "Rscript -e 'dyn.load(\"dist/libifcore_r.so\"); source(\"ifcore.R\"); print(illca_info())'",
     "Rf_* registration, strict type/length input checks, "
     "SET_STRING_ELT names, u64-as-double"),
    ("Go", "ifcore.go", None,
     "go run probe.go (cgo, -L dist -lifcore)",
     "cgo PartInfo struct mirroring"),
    ("Rust", "ifcore.rs", None,
     "rustc probe.rs -L dist -l ifcore && ./probe",
     "repr(C) PartInfo layout"),
    ("Swift", "IFCore.swift", None,
     "swiftc -I iF/bindings probe.swift -L dist -lifcore && ./probe",
     "module.modulemap CIfCore import; NULL/layout guards"),
    ("Zig", "ifcore.zig", None,
     "zig run probe.zig -L dist -lifcore",
     "extern struct layout vs abi.PartInfo"),
]

# Files that declare the ABI under its C names: every core name
# must appear, not just a declaration-token count that comments
# or duplicates could inflate.
FULL_NAME_FILES = [
    "IFCore.cs", "ifcore.cr", "ifcore.d", "ifcore.h",
    "ifcore.jl", "ifcore.lua", "ifcore.nim", "ifcore.php",
    "ifcore.pl", "ifcore.py", "ifcore.rb", "ifcore.rs",
    "ifcore.zig", "ifcore_jni.zig", "ifcore_napi.zig",
    "ifcore_nif.zig", "ifcore_nif_elixir.zig",
    "ifcore_ocaml_stub.zig", "ifcore_r.zig",
]

# Host-name bindings: the C name is camelCased by the binding
# (illca_version -> illcaVersion, if_version_string ->
# versionString, if_template_eval -> templateEval). Every host
# name must appear; a token count alone cannot prove that.
HOST_NAME_FILES = ["IFCore.java", "IFCore.kt", "IFCore.scala",
                   "ifcore.js"]


def host_name(core_name):
    special = {
        "illca_version": "illcaVersion",
        "fin_version": "finVersion",
        "if_version": "ifVersion",
        "if_version_string": "versionString",
        "if_error_string": "errorString",
        "if_init": "init",
    }
    if core_name in special:
        return special[core_name]
    rest = core_name[3:] if core_name.startswith("if_") else core_name
    parts = rest.split("_")
    return parts[0] + "".join(part[:1].upper() + part[1:]
                               for part in parts[1:])


def embedded_bindings():
    """Parse the doBindings file table out of iF/ifcm.zig.

    Returns {name: text} or None when the table shape is not
    found. Mechanical reading only; nothing is generated.
    """
    marker = b"const files = [_][2][]const u8{"
    problems = []
    src = read_bytes_bounded(ROOT / "iF" / "ifcm.zig", problems)
    if src is None or src.count(marker) != 1:
        return None
    at = src.find(marker)
    if at < 0:
        return None
    i = at + len(marker)
    strings = []
    while i < len(src):
        ch = src[i:i + 1]
        if ch == b'"':
            i += 1
            out = bytearray()
            while i < len(src) and src[i:i + 1] != b'"':
                if src[i:i + 1] == b"\\":
                    esc = src[i + 1:i + 2]
                    simple = {b"n": b"\n", b"r": b"\r", b"t": b"\t",
                              b"\\": b"\\", b'"': b'"', b"'": b"'"}
                    if esc in simple:
                        out += simple[esc]
                        i += 2
                    elif esc == b"x":
                        try:
                            out.append(int(src[i + 2:i + 4], 16))
                        except ValueError:
                            return None
                        i += 4
                    elif esc == b"u" and src[i + 2:i + 3] == b"{":
                        try:
                            end = src.index(b"}", i)
                            out += chr(int(src[i + 3:end], 16)).encode("utf-8")
                        except (ValueError, OverflowError):
                            return None
                        i = end + 1
                    else:
                        return None
                else:
                    out.append(src[i])
                    i += 1
            if i >= len(src):
                return None
            i += 1
            strings.append(bytes(out))
        elif src.startswith(b"};", i) and strings:
            break
        else:
            i += 1
    if len(strings) % 2 != 0:
        return None
    try:
        names = [name.decode("utf-8") for name in strings[0::2]]
    except UnicodeDecodeError:
        return None
    if len(set(names)) != len(names):
        return None
    # Names are joined onto the bindings dir for comparison; a
    # "../" name would read outside the tree.
    if any(not name or "/" in name or "\\" in name
           or name in (".", "..") for name in names):
        return None
    return dict(zip(names, strings[1::2]))


# Bindings whose host names differ from the C names in a fixed
# way: every expected name must appear, not just a token count.
# Dart/Haskell call the three PartInfo wrappers instead of the
# by-value info functions; Erlang/Elixir/OCaml/R rename
# if_template_answer to template_answer.
WRAPPER_FILES = ["ifcore.dart", "IFCore.hs"]
RENAMED_FILES = ["ifcore.erl", "ifcore.ex", "ifcore.ml", "ifcore.R"]

# Zig sources whose exports are exactly the header declarations.
EXPORT_SOURCES = [
    "iF/illca/illca.zig", "iF/Fin/fin.zig", "iF/api.zig",
    "iF/template.zig", "iF/bindings/ifcore_partinfo_wrap.zig",
]

HEADER_DECL = re.compile(
    r"^(?:uint32_t|uint64_t|int|void|const char\*|if_part_info)"
    r"\s+(\w+)\(", re.M)


def read_bytes_bounded(path, problems, limit=16 * 1024 * 1024):
    try:
        if path.is_symlink():
            problems.append(f"{path.name}: binding file is a symlink")
            return None
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
                     | getattr(os, "O_NOFOLLOW", 0))
        try:
            info = os.fstat(fd)
            if not stat.S_ISREG(info.st_mode):
                problems.append(f"{path.name}: not a regular file")
                return None
            if info.st_size > limit:
                problems.append(f"{path.name}: file over {limit} bytes")
                return None
            chunks = []
            total = 0
            while True:
                chunk = os.read(fd, 65536)
                if not chunk:
                    break
                total += len(chunk)
                if total > limit:
                    problems.append(f"{path.name}: file over {limit} bytes")
                    return None
                chunks.append(chunk)
            after = os.fstat(fd)
            if (after.st_size, after.st_mtime_ns, after.st_ino) != \
                    (info.st_size, info.st_mtime_ns, info.st_ino) \
                    or total != info.st_size:
                problems.append(f"{path.name}: changed while reading")
                return None
            return b"".join(chunks)
        finally:
            os.close(fd)
    except OSError as exc:
        problems.append(f"{path.name}: unreadable ({exc})")
        return None


def read_text(path, problems):
    data = read_bytes_bounded(path, problems, 4 * 1024 * 1024)
    if data is None:
        return ""
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError as exc:
        problems.append(f"{path.name}: unreadable ({exc})")
        return ""


def main(argv):
    if len(argv) > 2:
        print("usage: binding-toolchain-plan.py [plan|check]",
              file=sys.stderr)
        return 2
    mode = argv[1] if len(argv) > 1 else "plan"
    if mode not in ("plan", "check"):
        print("usage: binding-toolchain-plan.py [plan|check]",
              file=sys.stderr)
        return 2
    problems = []
    header = read_text(BIND / "ifcore.h", problems)
    decls = HEADER_DECL.findall(header)
    if len(decls) != 53:
        problems.append(f"ifcore.h declares {len(decls)}, expected 53")
    if len(set(decls)) != len(decls):
        problems.append("ifcore.h has duplicate declarations")
    wrappers = [d for d in decls if d.endswith("_info_into")]
    if len(wrappers) != 3:
        problems.append(f"wrapper declarations {len(wrappers)}, expected 3")
    try:
        entries = sorted(BIND.iterdir())
    except OSError as exc:
        print(f"PROBLEM: bindings directory unreadable ({exc})")
        return 1
    files = sorted(p.name for p in entries
                   if p.is_file() and not p.is_symlink())
    for p in entries:
        if p.is_symlink():
            problems.append(f"{p.name}: binding entry is a symlink")
        elif not p.is_file():
            problems.append(f"{p.name}: binding entry is not a file")
    if len(files) != 45:
        problems.append(f"binding files {len(files)}, expected 45")
    core = [d for d in decls if not d.endswith("_info_into")]
    if len(core) != 50:
        problems.append(f"core declarations {len(core)}, expected 50")
    for name in FULL_NAME_FILES:
        text = read_text(BIND / name, problems)
        missing = [d for d in core
                   if not re.search(r"\b" + re.escape(d) + r"\b", text)]
        if missing:
            problems.append(f"{name}: missing core declarations {missing}")
    for name in WRAPPER_FILES:
        text = read_text(BIND / name, problems)
        want = [d for d in core if not d.endswith("_info")] + wrappers
        missing = [d for d in want
                   if not re.search(r"\b" + re.escape(d) + r"\b", text)]
        if missing:
            problems.append(f"{name}: missing declarations {missing}")
    for name in RENAMED_FILES:
        text = read_text(BIND / name, problems)
        want = ["template_answer" if d == "if_template_answer" else d
                for d in core]
        missing = [d for d in want
                   if not re.search(r"\b" + re.escape(d) + r"\b", text)]
        if missing:
            problems.append(f"{name}: missing declarations {missing}")
    # Header declarations must equal the Zig exports they bind:
    # a renamed/added export on either side is drift, even when
    # every binding file still matches the embedded generator.
    exported = []
    for rel in EXPORT_SOURCES:
        text = read_text(ROOT / rel, problems)
        for quoted, plain in re.findall(
                r'^export fn (?:@"([^"]+)"|(\w+))\(', text, re.M):
            exported.append(quoted or plain)
    if sorted(exported) != sorted(decls):
        problems.append(
            f"header/Zig export drift: header-only "
            f"{sorted(set(decls) - set(exported))}, zig-only "
            f"{sorted(set(exported) - set(decls))}")
    if len(exported) != len(set(exported)):
        problems.append("duplicate Zig exports across core sources")
    # Error codes, capability bits and the version string are
    # part of the ABI contract between abi.zig and the header.
    abi = read_text(ROOT / "iF" / "abi.zig", problems)
    for const, define in [
            ("OK", "IF_OK"), ("ERR_INVALID", "IF_ERR_INVALID"),
            ("ERR_NOT_INITIALIZED", "IF_ERR_NOT_INITIALIZED"),
            ("ERR_NOT_IMPLEMENTED", "IF_ERR_NOT_IMPLEMENTED"),
            ("ERR_OUT_OF_MEMORY", "IF_ERR_OUT_OF_MEMORY"),
            ("ERR_NETWORK", "IF_ERR_NETWORK"),
            ("ERR_TIMEOUT", "IF_ERR_TIMEOUT"),
            ("ERR_CANCELLED", "IF_ERR_CANCELLED"),
            ("ERR_UNSUPPORTED", "IF_ERR_UNSUPPORTED")]:
        zig = re.search(r"pub const " + const + r": c_int = (-?\d+);", abi)
        hdr = re.search(r"#define " + define + r" \((-?\d+)\)", header)
        if define == "IF_OK":
            hdr = re.search(r"#define IF_OK (-?\d+)", header)
        if not zig or not hdr or zig.group(1) != hdr.group(1):
            problems.append(f"error code drift: {const} vs {define}")
    for const, define in [
            ("CAP_EVAL", "IF_CAP_EVAL"), ("CAP_RENDER", "IF_CAP_RENDER"),
            ("CAP_TOR", "IF_CAP_TOR"), ("CAP_JIT", "IF_CAP_JIT")]:
        zig = re.search(r"pub const " + const + r": u32 = 1 << (\d+);", abi)
        hdr = re.search(r"#define " + define + r" \(1u << (\d+)\)", header)
        if not zig or not hdr or zig.group(1) != hdr.group(1):
            problems.append(f"capability bit drift: {const} vs {define}")
    if 'version_string: [*:0]const u8 = "v0.1a1"' not in abi:
        problems.append("abi.zig version_string is not v0.1a1")
    template = read_text(ROOT / "iF" / "template.zig", problems)
    if 'return "v0.1a1";' not in template:
        problems.append("template.zig version is not v0.1a1")
    for name in HOST_NAME_FILES:
        text = read_text(BIND / name, problems)
        missing = [host_name(d) for d in core
                   if not re.search(r"\b" + re.escape(host_name(d)) + r"\b",
                                    text)]
        if missing:
            problems.append(f"{name}: missing host declarations {missing}")
    for line in header.splitlines():
        stripped = line.strip()
        if (stripped.endswith(");") and "(" in stripped
                and not stripped.startswith(("//", "/*", "*", "#",
                                             "typedef", "}"))
                and not HEADER_DECL.match(stripped)):
            problems.append(f"ifcore.h: unrecognized declaration: {stripped}")
    # PartInfo field order in every hand-mirrored layout.
    for rel, pattern in [
            ("iF/abi.zig",
             r"size: u32,\s+name: \[\*:0\]const u8,\s+version: u32,"),
            ("iF/bindings/ifcore.h",
             r"uint32_t size;\s+const char\* name;\s+uint32_t version;"),
            ("iF/bindings/ifcore.py",
             r"\('size', ctypes\.c_uint32\), \('name', ctypes\.c_char_p\),"
             r"\s+\('version', ctypes\.c_uint32\)"),
            ("iF/bindings/ifcore.rs",
             r"#\[repr\(C\)\][\s\S]*?pub size: u32,\s+pub name: "
             r"\*const c_char,\s+pub version: u32,"),
            ("iF/bindings/ifcore.zig",
             r"size: u32,\s+name: \[\*:0\]const u8,\s+version: u32,"),
            ("iF/bindings/IFCore.cs",
             r"LayoutKind\.Sequential[\s\S]*?public uint Size;\s+"
             r"public IntPtr Name;\s+public uint Version;"),
            ("iF/bindings/ifcore.dart",
             r"external int size;\s+external Pointer<Uint8> name;"
             r"\s+@Uint32\(\)\s+external int version;"),
            ("iF/bindings/ifcore.php",
             r"unsigned int size; const char\* name; "
             r"unsigned int version;"),
            ("iF/bindings/ifcore.rb",
             r"'unsigned int size', 'char\* name',\s+"
             r"'unsigned int version'"),
            ("iF/bindings/ifcore.cr",
             r"size : UInt32\s+name : UInt8\*\s+version : UInt32"),
            ("iF/bindings/ifcore.nim",
             r"size\*: uint32\s+name\*: cstring\s+version\*: uint32"),
            ("iF/bindings/ifcore.d",
             r"uint size;\s+const\(char\)\* name;\s+uint version_;"),
            ("iF/bindings/ifcore.jl",
             r"size::UInt32\s+name::Cstring\s+version::UInt32"),
            ("iF/bindings/ifcore.lua",
             r"unsigned int size; const char\* name; "
             r"unsigned int version;"),
            ("iF/bindings/ifcore.pl",
             r"uint32 => 'size', string => 'name',\s+"
             r"uint32 => 'version'")]:
        if not re.search(pattern, read_text(ROOT / rel, problems)):
            problems.append(f"{rel}: PartInfo layout drift")
    embedded = embedded_bindings()
    if embedded is None:
        problems.append("doBindings embedded table not parseable")
    else:
        if sorted(embedded) != files:
            problems.append(
                f"embedded binding set differs from disk: "
                f"embedded-only {sorted(set(embedded) - set(files))}, "
                f"disk-only {sorted(set(files) - set(embedded))}")
        for name, data in sorted(embedded.items()):
            disk = BIND / name
            if disk.is_symlink() or not disk.is_file():
                continue
            disk_data = read_bytes_bounded(disk, problems, 4 * 1024 * 1024)
            if disk_data is not None and disk_data != data:
                problems.append(f"{name}: embedded generator copy drifted from disk")
    # No binding may name a core symbol that does not exist: a
    # typo'd extra declaration is drift the presence checks miss.
    known = set(decls) | {"if_part_info"}
    for name in files:
        text = read_text(BIND / name, problems)
        named = set(re.findall(r"\b(?:if|illca|fin)_[a-z0-9_]+\b", text))
        extra = sorted(named - known
                       - {d + "_rs" for d in decls})
        if extra:
            problems.append(f"{name}: unknown core names {extra}")
    for lang, name, token, _cmd, _risk in ROWS:
        path = BIND / name
        if not path.is_file():
            problems.append(f"{lang}: missing {name}")
            continue
        if token is not None:
            count = read_text(path, problems).count(token)
            if count < 50:
                problems.append(
                    f"{lang}: {name} has {count} declarations, expected >=50")
    if mode == "check":
        for problem in problems:
            print(f"PROBLEM: {problem}")
        print(f"binding declarations: header={len(decls)} "
              f"(core 50 + wrapper {len(wrappers)}), files={len(files)}, "
              f"problems={len(problems)}; no toolchain was run")
        return 1 if problems else 0
    print("Binding toolchain verification plan (nothing is run here).")
    print("Prerequisite: `ifcm bindings` output in dist/ "
          "(libifcore + glue), built for the host target.")
    print("Every check must call at least: version, illca_info "
          "(size/name/version), template eval_into with a "
          "too-small buffer, and one setter/getter round-trip.")
    print()
    for lang, name, _token, cmd, risk in ROWS:
        print(f"{lang} ({name}):")
        print(f"  run:  {cmd}")
        print(f"  risk: {risk}")
    print()
    print("Full C-name bindings and the Zig glue files are")
    print("name-checked above, as are the camelCase host names in")
    print("Java/Kotlin/Scala/Node, the wrapper names in Dart/")
    print("Haskell and the renamed names in Erlang/Elixir/OCaml/R.")
    print("Header declarations are also checked against the Zig")
    print("exports, error codes and capability bits. Subset")
    print("bindings (d.ts,")
    print("MATLAB, Ada, Fortran, shell, WAT, Swift/Go wrappers,")
    print("build.rs) declare a subset by design; verify they load")
    print("and call version/info, never claim full-ABI coverage.")
    for problem in problems:
        print(f"PROBLEM: {problem}")
    return 1 if problems else 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except BrokenPipeError:
        sys.exit(1)
