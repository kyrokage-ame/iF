#!/bin/sh
# Prepare the arbitrary-combination matrix for iFCM combo.
# This script never builds anything: it lists every subset, the
# dependency closure iFCM must auto-add, the exact command to run
# for each, and the invalid combinations that must fail loudly.
# Running those commands is a separate, explicit step.
#
# The pool has exactly one definition: iF/matrix-pool.txt, which
# `ifcm verify` embeds and this script reads. Neither side
# hardcodes the pool, so the subset definition cannot drift.
# A subset's closure is computed from each part's own
# `// ifcm: provides=... requires=...` declaration. Subsets are
# therefore not "standalone" claims: the closure is part of the
# combination being tested, and reports must say so.
set -eu
cd "$(dirname "$0")/.."
[ -f iF/ifcm.zig ] && [ ! -L iF/ifcm.zig ] && [ ! -L iF ] || { echo "refusing: this is not the iF tree (iF/ifcm.zig missing); the script was reached through a wrong or symlinked path" >&2; exit 1; }

MODE="${1-plan}"
OUT_DIR="${OUT_DIR-combo-matrix}"
ROOT_DIR="${ROOT_DIR-.}"
ZIG_BIN="${ZIG-zig}"
POOL_FILE="iF/matrix-pool.txt"

die() { echo "prepare-combo-matrix: $*" >&2; exit 2; }

# Values printed into copy-paste commands must not smuggle shell.
case "$ROOT_DIR" in
  ''|-*|*[!A-Za-z0-9_./-]*) die "ROOT_DIR has characters unsafe for printed commands: $ROOT_DIR" ;;
esac
case "$ZIG_BIN" in
  ''|-*|*[!A-Za-z0-9_./-]*) die "ZIG has characters unsafe for printed commands: $ZIG_BIN" ;;
esac
# OUT_DIR is printed into copy-paste commands and result
# paths; shell metacharacters or whitespace in it would make
# the printed contract a different command than it looks.
case "$OUT_DIR" in
  ''|/*|.|..|../*|*/../*|*/..|-*|*[!A-Za-z0-9_./+-]*) die "refusing OUT_DIR=$OUT_DIR (relative path under the tree only)" ;;
esac

# A symlinked OUT_DIR component redirects every write below it.
check_out_dir() {
  _p="$OUT_DIR"
  while [ -n "$_p" ] && [ "$_p" != "." ] && [ "$_p" != "/" ]; do
    [ -L "$_p" ] && die "refusing symlinked OUT_DIR component: $_p"
    case "$_p" in */*) _p="${_p%/*}" ;; *) break ;; esac
  done
}
check_out_dir

sha256_file() {
  # Regular files only: hashing a FIFO/device would block forever.
  [ -f "$1" ] || { echo "not a regular file: $1" >&2; return 1; }
  # A dash-leading name is an option to the hash tool, not a file.
  case "$1" in -*) set -- "./$1" ;; esac
  # Capture, do not pipe: a pipeline masks the hash tool's exit
  # status in POSIX sh and would record an empty hash.
  if command -v sha256sum >/dev/null 2>&1; then
    out=$(sha256sum "$1") || return 1
  elif command -v shasum >/dev/null 2>&1; then
    out=$(shasum -a 256 "$1") || return 1
  else
    echo "sha256sum or shasum is required" >&2
    return 1
  fi
  hash=${out%% *}
  case "$hash" in
    ''|*[!0-9a-f]*) echo "bad sha256 output for $1" >&2; return 1 ;;
  esac
  [ "${#hash}" -eq 64 ] || { echo "bad sha256 length for $1" >&2; return 1; }
  printf '%s\n' "$hash"
}

# Pool lines: "<capability> <path>", # comments and blanks skipped.
pool_entries() {
  [ ! -L "$POOL_FILE" ] || die "refusing symlinked pool file: $POOL_FILE"
  [ -f "$POOL_FILE" ] || die "missing $POOL_FILE"
  while read -r name path extra || [ -n "$name" ]; do
    case "$name" in ''|'#'*) continue ;; esac
    [ -n "$path" ] && [ -z "$extra" ] || die "bad pool line: $name $path $extra"
    case "$name" in *[!A-Za-z0-9_]*|[0-9]*) die "bad capability name in pool: $name" ;; esac
    case "$path" in /*|*[!A-Za-z0-9_./-]*|//*|./*|*/./*|*/.|../*|*/../*|*/..|.|..|-*|*/-*)
      die "bad pool path: $path" ;; esac
    printf '%s %s\n' "$name" "$path"
  done < "$POOL_FILE"
}

# Entries are "<name> <path>" lines with restricted charsets, so
# word-pair iteration in the current shell is exact and no
# pipeline can mask a producer failure behind cut/wc/while.
pool_names() {
  _entries=$(pool_entries) || return 1
  set -- $_entries
  while [ "$#" -ge 2 ]; do
    printf '%s\n' "$1"
    shift 2
  done
}
pool_count() {
  _entries=$(pool_entries) || return 1
  set -- $_entries
  printf '%s\n' "$(( $# / 2 ))"
}

part_path() {
  _want_part=$1
  _entries=$(pool_entries) || return 1
  set -- $_entries
  while [ "$#" -ge 2 ]; do
    if [ "$1" = "$_want_part" ]; then printf '%s\n' "$2"; fi
    shift 2
  done
}

part_requires() {
  p=$(part_path "$1") || return 1
  [ -n "$p" ] || return 1
  [ ! -L "$p" ] || return 1
  # All declaration lines and all requires= tokens merge,
  # matching ifcm parseDecl. An optional marker sits before any
  # version constraint (abi?>=1), so a token containing ? is
  # optional and does not force closure. Pure shell tokenizing:
  # the old sed|tr|sed|tr|while|sort pipeline masked every
  # producer failure behind sort's exit 0, silently shrinking
  # the closure. Globbing is off so tokens cannot expand.
  decl=$(sed -n 's|^[[:space:]]*// ifcm:||p' "$p") || return 1
  # Dedupe in-shell: piping the token loop into sort -u masked a
  # producer failure behind sort's exit 0, shrinking the closure.
  set -f
  _seen=" "
  for word in $decl; do
    case "$word" in
      requires=*)
        rest=${word#requires=}
        while [ -n "$rest" ]; do
          case "$rest" in
            *,*) token=${rest%%,*}; rest=${rest#*,} ;;
            *) token=$rest; rest="" ;;
          esac
          case "$token" in
            ''|*'?'*) ;;
            *)
              req_name=${token%%[@<>=]*}
              case "$_seen" in
                *" $req_name "*) ;;
                *) _seen="$_seen$req_name "; printf '%s\n' "$req_name" ;;
              esac
              ;;
          esac
        done
        ;;
    esac
  done
  set +f
}

in_list() {
  case " $2 " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

# Transitive closure of a subset, printed in pool order.
closure_of() {
  _pool_names=$(pool_names) || return 1
  _pool_spaced=""
  for _n in $_pool_names; do _pool_spaced="$_pool_spaced $_n"; done
  closure=" $1 "
  changed=1
  while [ "$changed" -eq 1 ]; do
    changed=0
    for part in $closure; do
      # Capture: $(...) in a for list masks part_requires failing
      # and would report a closure missing real dependencies.
      reqs=$(part_requires "$part") || return 1
      for req in $reqs; do
        # A requirement outside the pool must fail, not be
        # silently dropped from the printed closure.
        in_list "$req" "$_pool_spaced" || return 1
        if ! in_list "$req" "$closure"; then
          closure="$closure$req "
          changed=1
        fi
      done
    done
  done
  names=$(pool_names) || return 1
  out=""
  for part in $names; do
    if in_list "$part" "$closure"; then out="$out $part"; fi
  done
  printf '%s' "$out"
}

# Print "subset | closure" for every non-empty subset of the pool.
matrix_rows() {
  count=$(pool_count) || return 1
  names=$(pool_names) || return 1
  limit=1
  i=0
  while [ "$i" -lt "$count" ]; do limit=$((limit * 2)); i=$((i + 1)); done
  mask=1
  while [ "$mask" -lt "$limit" ]; do
    subset=""
    bit=1
    for part in $names; do
      if [ $((mask & bit)) -ne 0 ]; then subset="$subset $part"; fi
      bit=$((bit * 2))
    done
    closure=$(closure_of "$subset") || return 1
    printf '%s |%s\n' "$subset" "$closure"
    mask=$((mask + 1))
  done
}

files_csv() {
  out=""
  for part in $1; do
    p=$(part_path "$part") || return 1
    [ -n "$p" ] || return 1
    if [ -n "$out" ]; then out="$out,$p"; else out="$p"; fi
  done
  printf '%s' "$out"
}

check() {
  count=$(pool_count) || die "cannot read pool entries"
  [ "$count" -ge 1 ] && [ "$count" -le 10 ] ||
    die "pool must have 1..10 parts (2^n subsets), has $count"
  # Capture producers before piping: sort/uniq exit 0 even when
  # pool_names/pool_entries died, waving a bad pool past check.
  names=$(pool_names) || die "cannot read pool names"
  sorted_names=$(printf '%s\n' "$names" | sort) || die "cannot sort pool names"
  dup=$(printf '%s\n' "$sorted_names" | uniq -d) || die "cannot check duplicate pool names"
  [ -z "$dup" ] || die "duplicate pool capability: $dup"
  entries=$(pool_entries) || die "cannot read pool entries"
  entry_paths=""
  set -- $entries
  while [ "$#" -ge 2 ]; do
    entry_paths="$entry_paths$2
"
    shift 2
  done
  sorted_paths=$(printf '%s\n' "$entry_paths" | sort) || die "cannot sort pool paths"
  dup_path=$(printf '%s\n' "$sorted_paths" | uniq -d) || die "cannot check duplicate pool paths"
  [ -z "$dup_path" ] || die "duplicate pool path: $dup_path"
  printf '%s\n' "$entries" | while read -r name path; do
    [ ! -L "$path" ] || die "refusing symlinked pool file: $path"
    [ -f "$path" ] || die "missing pool file: $path"
    grep -Eq "^[[:space:]]*// ifcm:.*(^|[[:space:]])provides=$name(@[0-9A-Za-z.+-]+)?([[:space:]]|\$)" "$path" ||
      die "$path has no '// ifcm: provides=$name' declaration"
  done || die "pool file check failed"
  # The pool must be dependency-closed, or closure rows would name
  # parts outside the matrix.
  names_spaced=""
  for _n in $names; do names_spaced="$names_spaced $_n"; done
  for part in $names; do
    reqs=$(part_requires "$part") || die "cannot read requires of $part"
    for req in $reqs; do
      in_list "$req" "$names_spaced" ||
        die "pool is not dependency-closed: $part requires $req"
    done
  done
  [ -f iF/ifcm.zig ] || die "missing iF/ifcm.zig"
  grep -q '@embedFile("matrix-pool.txt")' iF/ifcm.zig ||
    die "iF/ifcm.zig does not embed matrix-pool.txt; verify/matrix definitions may drift"
  echo "preconditions ok: pool from $POOL_FILE ($names_spaced)"
  subsets=$(( (1 << count) - 1 ))
  echo "matrix: $subsets non-empty subsets, each with dependency closure"
  echo "nothing was built"
}

manifest() {
  check >/dev/null
  mkdir -p "$OUT_DIR"
  manifest="$OUT_DIR/combo-matrix-manifest.txt"
  for target in "$manifest" "$manifest.tmp" "$manifest.sha256" \
      "$manifest.sha256.tmp"; do
    [ -L "$target" ] && die "refusing symlinked manifest path: $target"
    if [ -e "$target" ] && [ ! -f "$target" ]; then
      die "refusing non-regular manifest path: $target"
    fi
  done
  {
    echo "# iF arbitrary-combination matrix (preparation only, no builds)"
    echo "# pool file: $POOL_FILE"
    printf 'pool-file %s ' "$POOL_FILE"
    sha256_file "$POOL_FILE" || die "cannot hash $POOL_FILE"
    pool_rows=$(pool_entries) || die "cannot read pool entries"
    # Current-shell loop via names+part_path: a pipeline subshell
    # would mask a hash failure and ship a short manifest.
    pool_names_list=$(pool_names) || die "cannot read pool names"
    for name in $pool_names_list; do
      path=$(part_path "$name") || die "cannot resolve pool part $name"
      printf 'pool %s %s ' "$name" "$path"
      sha256_file "$path" || die "cannot hash $path"
    done
    printf 'ifcm iF/ifcm.zig '
    sha256_file iF/ifcm.zig || die "cannot hash iF/ifcm.zig"
    matrix_data=$(matrix_rows) || die "cannot compute matrix rows"
    printf '%s\n' "$matrix_data" | while IFS='|' read -r subset closure; do
      echo "subset:$subset closure:$closure"
    done
  } > "$manifest.tmp"
  manifest_sha=$(sha256_file "$manifest.tmp") ||
    die "cannot hash the new manifest"
  printf '%s  %s\n' "$manifest_sha" "${manifest##*/}" > "$manifest.sha256.tmp"
  mv "$manifest.tmp" "$manifest"
  mv "$manifest.sha256.tmp" "$manifest.sha256"
  echo "manifest: $manifest"
  cat "$manifest.sha256"
  subset_count=$(grep -c '^subset:' "$manifest") ||
    die "cannot count manifest subsets"
  # The printed count must be the whole matrix, not however many
  # rows survived writing: a short manifest is a failed manifest.
  pool_total=$(pool_count) || die "cannot read pool entries"
  [ "$subset_count" -eq $(( (1 << pool_total) - 1 )) ] ||
    die "manifest lists $subset_count subsets, expected $(( (1 << pool_total) - 1 ))"
  echo "subsets: $subset_count"
}

plan() {
  check >/dev/null
  count=$(pool_count) || die "cannot read pool entries"
  subsets=$(( (1 << count) - 1 ))
  pool_names_list=$(pool_names) || die "cannot read pool names"
  names=""
  for _n in $pool_names_list; do
    if [ -n "$names" ]; then names="$names/$_n"; else names="$_n"; fi
  done
  cat <<EOF
Arbitrary-combination matrix plan (nothing is run by this script).

Build iFCM from source first (no distributed binary), e.g.:
  $ZIG_BIN run iF/ifcm.zig -- help

1) All $subsets non-empty subsets of $names (pool: $POOL_FILE).
   Each command selects exactly the subset; iFCM auto-adds the
   closure shown. A pass means subset+closure built, not the
   subset alone. Record pass/fail per row; do not drop rows.
EOF
  matrix_data=$(matrix_rows) || die "cannot compute matrix rows"
  printf '%s\n' "$matrix_data" | while IFS='|' read -r subset closure; do
    csv=$(files_csv "$subset") || die "cannot resolve subset files:$subset"
    echo "  subset:$subset closure:$closure"
    echo "    ifcm combo --root $ROOT_DIR --files $csv --archive libifcore-matrix.a"
  done || die "cannot print matrix rows"
  cat <<EOF

   The same matrix is available as: ifcm verify --root $ROOT_DIR
   (writes dist/verify-report.txt). Both read $POOL_FILE, so the
   rows are identical; still use one or the other per run and
   record which; do not merge counts from both.

2) Non-abi module resolution (custom part). Create this file
   outside the pool, then run the command; it must wire illca,
   fin and api as named modules, not only abi:
     // ifcm: provides=custom_example requires=illca,fin,api
     const illca = @import("illca");
     const fin = @import("fin");
     const api = @import("api");
     comptime { _ = illca; _ = fin; _ = api; }
     export fn custom_example_answer() callconv(.c) c_int { return 7; }
   Note: illca/fin/api modules declare no pub decls beyond their
   exports, so the example only proves module wiring. A part that
   needs another part's declarations must import a module that
   actually publishes them.
     ifcm combo --root $ROOT_DIR --files custom_example.zig

3) Target matrix for the core preset (same sources, four targets):
     ifcm combo --root $ROOT_DIR --preset core
     ifcm combo --root $ROOT_DIR --preset core --target aarch64-linux-gnu
     ifcm combo --root $ROOT_DIR --preset core --target aarch64-linux-musl
     ifcm combo --root $ROOT_DIR --preset core --target x86_64-linux-musl
   Cache keys include the target and the zig version, so rows
   must not reuse each other's objects; a hit on a first run of a
   new target or toolchain is a bug.

4) Invalid combinations: each must fail loudly with no archive
   update. Prepare the files, run manually, record the message:
   - duplicate provider: two files with provides=illca
   - cycle: a requires=b, b requires=a
   - missing provider: requires=nosuchpart
   - reserved name: provides=root (or std/builtin)
   - invalid name: provides=my-part
   - self requirement: provides=x requires=x
   - unknown preset: ifcm combo --preset nosuch
   - unknown option: ifcm combo --nosuch value
   - shell-unsafe target: ifcm combo --preset core --target 'x;id'
   - unscannable folder: ifcm combo --folders no/such/dir
   - discover with no declared parts: ifcm combo --discover EMPTYDIR
   - version mismatch: requires=abi>=99.0 against provides=abi@1.0
   - unversioned provider: requires=abi>=1.0 against provides=abi
   - conflict: provides=x conflicts=y with y also selected

5) Reporting gate: a matrix result must state subset count,
   pass count, fail count, closure rule, target(s), iFCM source
   hash (manifest mode), and that unrun rows are unmeasured.
   Partial runs are not a matrix pass.
EOF
}

[ "$#" -le 1 ] || die "unexpected extra argument: $2"
case "$MODE" in
  manifest) manifest ;;
  check) check ;;
  plan) plan ;;
  *) die "usage: $0 [manifest|check|plan]  (no mode builds anything)" ;;
esac
