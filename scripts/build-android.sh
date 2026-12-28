#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
[ -f build.zig ] && [ ! -L build.zig ] && [ -f iF/ifcm.zig ] && [ ! -L iF/ifcm.zig ] && [ ! -L iF ] || { echo "refusing: this is not the iF tree (build.zig + iF/ifcm.zig missing); the script was reached through a wrong or symlinked path" >&2; exit 1; }
ZIG="${ZIG-zig}"
ARCH="${ARCH-aarch64}"
API="${API-26}"
case "$API" in
  ''|*[!0-9]*|????*|0*) echo "unsupported API: $API (numeric, 21..99, no leading zeros)" >&2; exit 1 ;;
esac
[ "$API" -ge 21 ] && [ "$API" -le 99 ] || { echo "unsupported API: $API (21..99)" >&2; exit 1; }
case "$ARCH" in
  aarch64|x86_64|x86) TARGET="$ARCH-linux-android.$API" ;;
  arm) TARGET="arm-linux-androideabi.$API" ;;
  *) echo "unsupported ARCH: $ARCH (aarch64|x86_64|x86|arm)" >&2; exit 1 ;;
esac
[ "$#" -le 32 ] || { echo "refusing $# build steps (cap 32)" >&2; exit 1; }
seen_steps=" "
for arg in "$@"; do
  case "$arg" in
    ''|-*|*[!A-Za-z0-9_-]*)
      echo "refusing $arg: only plain build step names may be added; build options are fixed by this script" >&2; exit 1 ;;
  esac
  case "$seen_steps" in
    *" $arg "*) echo "refusing duplicate build step: $arg" >&2; exit 1 ;;
  esac
  seen_steps="$seen_steps$arg "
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

"$ZIG" build -Doptimize=ReleaseFast -Dtarget="$TARGET" "$@"
