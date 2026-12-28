#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ -f build.zig ] && [ ! -L build.zig ] && [ -f iF/ifcm.zig ] && [ ! -L iF/ifcm.zig ] && [ ! -L iF ] || { echo "refusing: this is not the iF tree (build.zig + iF/ifcm.zig missing); the script was reached through a wrong or symlinked path" >&2; exit 1; }
ZIG="${ZIG-zig}"
ARCH="${ARCH-x86_64}"
OUT="${OUT-zig-out/debian-$ARCH}"
[ "$#" -eq 0 ] || { echo "unexpected argument: $1" >&2; exit 1; }
case "$OUT" in
  ''|-*|/*|.|..|../*|*/..|*/../*) echo "refusing OUT=$OUT (relative path under the tree only)" >&2; exit 1 ;;
esac
# rm -rf / build --prefix through a symlinked component would
# write into its target: check every existing component of OUT
# before building, not just pkg itself afterwards.
check_path="$OUT"
while [ "$check_path" != "." ] && [ -n "$check_path" ]; do
  if [ -L "$check_path" ]; then
    echo "refusing symlinked path component: $check_path" >&2; exit 1
  fi
  case "$check_path" in
    */*) check_path="${check_path%/*}" ;;
    *) break ;;
  esac
done
if [ -L "$OUT/iFTester-v0.1a1-debian-$ARCH.deb" ]; then
  echo "refusing symlinked deb output" >&2; exit 1
fi
case "$OUT" in
  *[[:cntrl:]]*) echo "refusing OUT with control characters" >&2; exit 1 ;;
esac
command -v dpkg-deb >/dev/null || { echo "dpkg-deb not found" >&2; exit 1; }
case "$ARCH" in
  x86_64) DEB_ARCH=amd64; TRIPLET=x86_64-linux-gnu ;;
  aarch64) DEB_ARCH=arm64; TRIPLET=aarch64-linux-gnu ;;
  *) echo "unsupported ARCH: $ARCH" >&2; exit 1 ;;
esac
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
zig_major="${zig_version%%.*}"
[ "${#zig_major}" -le 6 ] || { echo "ZIG=$ZIG reports an implausible version: $zig_version" >&2; exit 1; }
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

"$ZIG" build -Doptimize=ReleaseFast -Dtarget="$ARCH-linux-gnu" --prefix "$OUT"
# The build itself could have swapped a path component for a
# symlink; rm -rf/cp below must not follow it out of the tree.
check_path="$OUT"
while [ "$check_path" != "." ] && [ -n "$check_path" ]; do
  if [ -L "$check_path" ]; then
    echo "refusing symlinked path component after build: $check_path" >&2; exit 1
  fi
  case "$check_path" in
    */*) check_path="${check_path%/*}" ;;
    *) break ;;
  esac
done
for d in "$OUT/bin" "$OUT/lib"; do
  [ -L "$d" ] && { echo "refusing symlinked build output directory: $d" >&2; exit 1; }
done
[ -L include ] && { echo "refusing symlinked include directory" >&2; exit 1; }
ROOT="$OUT/pkg"
if [ -L "$ROOT" ]; then echo "refusing symlinked $ROOT" >&2; exit 1; fi
rm -rf "$ROOT"
mkdir -p "$ROOT/DEBIAN" "$ROOT/usr/bin" "$ROOT/usr/lib/$TRIPLET" "$ROOT/usr/include/illca"
for f in "$OUT/bin/illca" "$OUT/bin/illca-browser" "$OUT/lib/libillca.a"; do
  [ -f "$f" ] || { echo "build output missing: $f" >&2; exit 1; }
  [ -L "$f" ] && { echo "refusing symlinked build output: $f" >&2; exit 1; }
  [ -s "$f" ] || { echo "refusing empty build output: $f" >&2; exit 1; }
done
# Non-empty garbage from a fake zig must not ship inside a deb
# that dpkg-deb happily parses: executables carry ELF magic and
# the static archive carries ar magic.
for f in "$OUT/bin/illca" "$OUT/bin/illca-browser"; do
  elf_magic="$(dd if="$f" bs=4 count=1 2>/dev/null)" || elf_magic=""
  case "$elf_magic" in
    "$(printf '\177ELF')") ;;
    *) echo "build output is not an ELF executable: $f" >&2; exit 1 ;;
  esac
done
# ELF magic alone would ship an x86_64 binary inside an arm64
# deb; e_machine must match the requested architecture.
case "$ARCH" in
  x86_64) want_machine=' 62 0' ;;
  aarch64) want_machine=' 183 0' ;;
esac
for f in "$OUT/bin/illca" "$OUT/bin/illca-browser"; do
  elf_machine=$(od -An -tu1 -j 18 -N 2 "$f" 2>/dev/null) || elf_machine=""
  elf_machine=$(printf '%s' "$elf_machine" | tr -s ' ')
  [ "$elf_machine" = "$want_machine" ] || { echo "build output e_machine $elf_machine does not match ARCH $ARCH: $f" >&2; exit 1; }
done
ar_magic="$(dd if="$OUT/lib/libillca.a" bs=7 count=1 2>/dev/null)" || ar_magic=""
[ "$ar_magic" = '!<arch>' ] || { echo "build output is not an ar archive: $OUT/lib/libillca.a" >&2; exit 1; }
cp "$OUT/bin/illca" "$OUT/bin/illca-browser" "$ROOT/usr/bin/"
cp "$OUT/lib/libillca.a" "$ROOT/usr/lib/$TRIPLET/"
TARGET="$ARCH-linux-gnu" STATIC="$OUT/lib/libillca.a" OUT="$ROOT/usr/lib/$TRIPLET/libillca.so.0.1.0" ZIG="$ZIG" scripts/make-shared.sh
ln -s libillca.so.0.1.0 "$ROOT/usr/lib/$TRIPLET/libillca.so.0"
ln -s libillca.so.0.1.0 "$ROOT/usr/lib/$TRIPLET/libillca.so"
set -- include/*.h
[ -f "$1" ] || { echo "no headers under include/" >&2; exit 1; }
[ "$#" -le 1024 ] || { echo "refusing $# headers (cap 1024)" >&2; exit 1; }
for f in "$@"; do
  [ -L "$f" ] && { echo "refusing symlinked header: $f" >&2; exit 1; }
  [ -f "$f" ] || { echo "refusing non-regular header: $f" >&2; exit 1; }
  [ -s "$f" ] || { echo "refusing empty header: $f" >&2; exit 1; }
done
cp -- "$@" "$ROOT/usr/include/illca/"
cat > "$ROOT/DEBIAN/control" <<EOF
Package: illca
Version: 0.1a1
Section: libs
Priority: optional
Architecture: $DEB_ARCH
Depends: libc6
Maintainer: kyrokage-ame
Description: Illca browser engine core and minimal verification browser
EOF
find "$ROOT" -type d -exec chmod 755 {} +
chmod 644 "$ROOT/DEBIAN/control"
chmod 755 "$ROOT/usr/bin/illca" "$ROOT/usr/bin/illca-browser"
# cp keeps source modes; a 600 header/library would ship unreadable.
chmod 644 "$ROOT/usr/lib/$TRIPLET/libillca.a"
chmod 644 -- "$ROOT"/usr/include/illca/*.h
DEB="$OUT/iFTester-v0.1a1-debian-$ARCH.deb"
[ -L "$DEB" ] && { echo "refusing symlinked deb output" >&2; exit 1; }
# mktemp, not a predictable $$ name a planted symlink could pre-claim.
DEB_TMP="$(mktemp "$OUT/.iFTester-debian-$ARCH.deb.XXXXXX")"
trap 'rm -f "$DEB_TMP"' EXIT HUP INT TERM
dpkg-deb --build --root-owner-group "$ROOT" "$DEB_TMP"
[ -f "$DEB_TMP" ] && [ -s "$DEB_TMP" ] && [ ! -L "$DEB_TMP" ] || { echo "dpkg-deb produced no regular non-empty deb" >&2; exit 1; }
# A fake dpkg-deb can write non-empty garbage and exit 0; the
# result must at least parse as a deb before it replaces DEB.
dpkg-deb --info "$DEB_TMP" >/dev/null || { echo "dpkg-deb output does not parse as a deb" >&2; exit 1; }
# A deb is an ar archive; a fake dpkg-deb that exits 0 for both
# --build and --info still has to produce that magic.
deb_magic="$(dd if="$DEB_TMP" bs=7 count=1 2>/dev/null)" || deb_magic=""
[ "$deb_magic" = '!<arch>' ] || { echo "dpkg-deb output is not an ar archive (deb)" >&2; exit 1; }
[ -L "$DEB" ] && { echo "refusing symlinked deb output" >&2; exit 1; }
# mv onto a directory that appeared since the first check would
# move the deb inside it and still exit 0.
[ -d "$DEB" ] && { echo "refusing directory deb output" >&2; exit 1; }
if [ -e "$DEB" ] && [ ! -f "$DEB" ]; then
  echo "refusing non-regular existing deb output" >&2; exit 1
fi
mv "$DEB_TMP" "$DEB"
trap - EXIT HUP INT TERM
echo "$OUT/iFTester-v0.1a1-debian-$ARCH.deb"
