#!/bin/sh
set -eu
set -f
ZIG="${ZIG-zig}"
TARGET="${TARGET:?set TARGET}"
STATIC="${STATIC:?set STATIC}"
OUT="${OUT:?set OUT}"
SONAME="${SONAME-libillca.so.0}"
LIBS="${LIBS--lm -lpthread}"
case "$TARGET" in
  ''|*[!A-Za-z0-9_.-]*) echo "unsupported TARGET: $TARGET" >&2; exit 1 ;;
esac
case "$SONAME" in
  ''|.|..|*[!A-Za-z0-9_.+-]*) echo "unsupported SONAME: $SONAME" >&2; exit 1 ;;
esac
# LIBS is word-split below, so every token must be a plain -l/-pthread
# flag; anything else could smuggle linker options or glob-expand.
lib_count=0
for lib in $LIBS; do
  lib_count=$((lib_count + 1))
  case "$lib" in
    -pthread) ;;
    -l?*)
      case "${lib#-l}" in
        *[!A-Za-z0-9_+.-]*) echo "unsupported LIBS token: $lib (only -l<name> and -pthread)" >&2; exit 1 ;;
      esac ;;
    *) echo "unsupported LIBS token: $lib (only -l<name> and -pthread)" >&2; exit 1 ;;
  esac
done
[ "$lib_count" -ge 1 ] || { echo "refusing empty LIBS (set LIBS to -l<name> tokens)" >&2; exit 1; }
[ "$#" -eq 0 ] || { echo "unexpected argument: $1 (linker options are fixed by this script)" >&2; exit 1; }
case "$TARGET" in
  *macos*|*darwin*|*ios*|*windows*)
    echo "make-shared.sh sets an ELF soname; target $TARGET needs its platform install-name/DLL rules instead" >&2
    exit 1 ;;
esac
# e_machine/e_ident class the output must carry for this target;
# a wrong-architecture ET_DYN is not the requested library.
case "$TARGET" in
  x86_64-*) want_machine=' 62 0'; want_class=2 ;;
  aarch64-*|arm64-*) want_machine=' 183 0'; want_class=2 ;;
  i386-*|i486-*|i586-*|i686-*|x86-*) want_machine=' 3 0'; want_class=1 ;;
  arm-*) want_machine=' 40 0'; want_class=1 ;;
  riscv64-*) want_machine=' 243 0'; want_class=2 ;;
  riscv32-*) want_machine=' 243 0'; want_class=1 ;;
  loongarch64-*) want_machine=' 258 0'; want_class=2 ;;
  *) echo "unsupported TARGET architecture: $TARGET" >&2; exit 1 ;;
esac
case "$STATIC" in
  -*) echo "unsupported STATIC: $STATIC" >&2; exit 1 ;;
esac
[ -f "$STATIC" ] || { echo "STATIC not found: $STATIC" >&2; exit 1; }
[ -L "$STATIC" ] && { echo "refusing symlinked STATIC: $STATIC" >&2; exit 1; }
[ -s "$STATIC" ] || { echo "refusing empty STATIC: $STATIC" >&2; exit 1; }
if [ -e "$OUT" ] && [ "$OUT" -ef "$STATIC" ]; then
  echo "OUT and STATIC are the same file: $OUT" >&2; exit 1
fi
case "$OUT" in
  -*) echo "unsupported OUT: $OUT" >&2; exit 1 ;;
esac
[ -L "$OUT" ] && { echo "refusing symlinked OUT: $OUT" >&2; exit 1; }
[ -d "$OUT" ] && { echo "refusing directory OUT: $OUT" >&2; exit 1; }
# An existing FIFO/device/socket at OUT would be silently
# replaced by the rename; only a regular file may be replaced.
if [ -e "$OUT" ] && [ ! -f "$OUT" ]; then
  echo "refusing non-regular existing OUT: $OUT" >&2; exit 1
fi
case "$OUT" in */*) OUT_DIR="${OUT%/*}" ;; *) OUT_DIR="." ;; esac
[ -d "$OUT_DIR" ] || { echo "OUT directory missing: $OUT_DIR" >&2; exit 1; }
# Every existing component, not just the last: a symlinked
# ancestor redirects the temp file and the rename alike.
check_path="$OUT_DIR"
while [ -n "$check_path" ] && [ "$check_path" != "." ] && [ "$check_path" != "/" ]; do
  [ -L "$check_path" ] && { echo "refusing symlinked OUT directory component: $check_path" >&2; exit 1; }
  case "$check_path" in */*) check_path="${check_path%/*}" ;; *) break ;; esac
done
# ZIG=true/echo would exit 0 and fake a successful build; require
# a real zig version string (numeric MAJOR.MINOR...) from it.
zig_version="$("$ZIG" version 2>/dev/null)" || { echo "cannot run ZIG=$ZIG (set ZIG to a real zig binary)" >&2; exit 1; }
case "$zig_version" in
  [0-9]*.[0-9]*) ;;
  *) echo "ZIG=$ZIG does not report a zig version: $zig_version" >&2; exit 1 ;;
esac
case "$zig_version" in
  *[!A-Za-z0-9.+_-]*|'') echo "ZIG=$ZIG reports a malformed version" >&2; exit 1 ;;
esac
[ "${#zig_version}" -le 64 ] || { echo "ZIG=$ZIG reports an overlong version" >&2; exit 1; }
# SOURCE_DATE_EPOCH, when set, must be canonical seconds: empty
# or malformed would be ignored by some tools and honoured by
# others, splitting one build into two date regimes.
case "${SOURCE_DATE_EPOCH+x}" in
  x)
    case "$SOURCE_DATE_EPOCH" in
      ''|*[!0-9]*|0?*|???????????*)
        echo "refusing SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH (canonical seconds, 0..2147483647)" >&2; exit 1 ;;
    esac
    if [ "${#SOURCE_DATE_EPOCH}" -eq 10 ]; then
      case "$SOURCE_DATE_EPOCH" in
        214748364[89]|21474836[5-9]*|2147483[7-9]*|214748[4-9]*|21474[9]*|2147[5-9]*|214[8-9]*|21[5-9]*|2[2-9]*|[3-9]*)
          echo "refusing SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH (canonical seconds, 0..2147483647)" >&2; exit 1 ;;
      esac
    fi
    ;;
esac
# A wrapper can print a version string; `zig env` must also name
# a real executable zig, or the "toolchain" is a script that can
# exit 0 without building anything.
zig_env="$("$ZIG" env 2>/dev/null)" || { echo "ZIG=$ZIG does not answer 'zig env' (set ZIG to a real zig binary)" >&2; exit 1; }
zig_exe="$(printf '%s\n' "$zig_env" | sed -n 's/^[[:space:]]*"zig_exe"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
case "$zig_exe" in
  ''|*\\*|*"
"*) echo "ZIG=$ZIG env has no plain zig_exe path" >&2; exit 1 ;;
esac
[ -f "$zig_exe" ] && [ -x "$zig_exe" ] || { echo "ZIG=$ZIG env zig_exe is not an executable file: $zig_exe" >&2; exit 1; }
case "${zig_exe##*/}" in
  *zig*) ;;
  *) echo "ZIG=$ZIG env zig_exe does not name zig: $zig_exe" >&2; exit 1 ;;
esac


# shellcheck disable=SC2086
TMP_OUT="$(mktemp "$OUT_DIR/.make-shared.XXXXXX")"
trap 'rm -f "$TMP_OUT"' EXIT HUP INT TERM
"$ZIG" cc -target "$TARGET" -shared -s -Wl,--whole-archive "$STATIC" -Wl,--no-whole-archive -Wl,-soname,"$SONAME" $LIBS -o "$TMP_OUT"
[ -f "$TMP_OUT" ] && [ -s "$TMP_OUT" ] && [ ! -L "$TMP_OUT" ] || { echo "linker produced no regular non-empty output" >&2; exit 1; }
# Non-empty garbage from a fake linker is not a shared library:
# the ELF magic must be there (this script is ELF-only above).
elf_magic="$(dd if="$TMP_OUT" bs=4 count=1 2>/dev/null)" || elf_magic=""
case "$elf_magic" in
  "$(printf '\177ELF')") ;;
  *) echo "linker output is not an ELF shared library" >&2; exit 1 ;;
esac
elf_size=$(wc -c < "$TMP_OUT") || { echo "cannot size linker output" >&2; exit 1; }
elf_size=$((elf_size))
[ "$elf_size" -ge 64 ] || { echo "linker output is a truncated ELF header" >&2; exit 1; }
# e_type at offset 16 must be ET_DYN (3), either byte order; an
# ELF relocatable/executable or magic-plus-garbage is not a
# shared library.
elf_type=$(od -An -tu1 -j 16 -N 2 "$TMP_OUT" 2>/dev/null) || elf_type=""
elf_type=$(printf '%s' "$elf_type" | tr -s ' ')
case "$elf_type" in
  ' 3 0'|' 0 3') ;;
  *) echo "linker output ELF type is not ET_DYN: $elf_type" >&2; exit 1 ;;
esac
elf_machine=$(od -An -tu1 -j 18 -N 2 "$TMP_OUT" 2>/dev/null) || elf_machine=""
elf_machine=$(printf '%s' "$elf_machine" | tr -s ' ')
want_machine_be=$(printf '%s' "$want_machine" | awk '{print " " $2 " " $1}')
case "$elf_machine" in
  "$want_machine"|"$want_machine_be") ;;
  *) echo "linker output e_machine $elf_machine does not match TARGET $TARGET" >&2; exit 1 ;;
esac
elf_class=$(od -An -tu1 -j 4 -N 1 "$TMP_OUT" 2>/dev/null) || elf_class=""
elf_class=$(printf '%s' "$elf_class" | tr -s ' ')
[ "$elf_class" = " $want_class" ] || { echo "linker output ELF class $elf_class does not match TARGET $TARGET" >&2; exit 1; }
chmod 755 "$TMP_OUT"
# Re-check at rename time: mv onto a directory that appeared
# since the first check would move the library inside it and
# still exit 0, and a swapped STATIC symlink means the bytes
# just linked are not from the checked archive.
[ -L "$OUT" ] && { echo "refusing symlinked OUT: $OUT" >&2; exit 1; }
[ -d "$OUT" ] && { echo "refusing directory OUT: $OUT" >&2; exit 1; }
if [ -e "$OUT" ] && [ ! -f "$OUT" ]; then
  echo "refusing non-regular existing OUT: $OUT" >&2; exit 1
fi
[ -L "$STATIC" ] && { echo "refusing symlinked STATIC: $STATIC" >&2; exit 1; }
mv "$TMP_OUT" "$OUT"
trap - EXIT HUP INT TERM
echo "$OUT"
