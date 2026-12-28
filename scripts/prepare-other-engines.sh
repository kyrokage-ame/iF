#!/bin/sh
# Prepare same-conditions Chrome/Firefox/Safari runs for the
# test262/WPT comparison. This script never runs a browser: it
# checks the denominator-manifest gate, records engine binary
# identity, and writes the exact result-file contract each runner
# must emit. Running the suites is a separate, explicit step.
set -eu
cd "$(dirname "$0")/.."
[ -f iF/ifcm.zig ] && [ ! -L iF/ifcm.zig ] && [ ! -L iF ] || { echo "refusing: this is not the iF tree (iF/ifcm.zig missing); the script was reached through a wrong or symlinked path" >&2; exit 1; }

MODE="${1-plan}"
OUT_DIR="${OUT_DIR-compat-compare}"
JOBS="${JOBS-4}"
SEED="${SEED-1}"
TIMEOUT_TEST262="${TIMEOUT_TEST262-5}"
TIMEOUT_WPT="${TIMEOUT_WPT-8}"
WPT_HARNESS="${WPT_HARNESS-real}"
CHROME_BIN="${CHROME_BIN-}"
FIREFOX_BIN="${FIREFOX_BIN-}"
SAFARI_BIN="${SAFARI_BIN-}"
IF_BIN="${IF_BIN-}"

die() { echo "prepare-other-engines: $*" >&2; exit 2; }

check_knob() {
  # Direct per-variable check: word-splitting a combined string
  # would let "1 2" pass on its first token. Canonical decimal
  # only, so the manifest/JSON spelling cannot drift.
  case "$2" in
    ''|*[!0-9]*|?????*|0?*) die "$1 must be a canonical number 0..9999: $2" ;;
  esac
}
check_knob JOBS "$JOBS"
check_knob SEED "$SEED"
check_knob TIMEOUT_TEST262 "$TIMEOUT_TEST262"
check_knob TIMEOUT_WPT "$TIMEOUT_WPT"
[ "$JOBS" -ge 1 ] && [ "$JOBS" -le 256 ] || die "JOBS must be 1..256"
[ "$TIMEOUT_TEST262" -ge 1 ] && [ "$TIMEOUT_TEST262" -le 3600 ] || die "TIMEOUT_TEST262 must be 1..3600"
[ "$TIMEOUT_WPT" -ge 1 ] && [ "$TIMEOUT_WPT" -le 3600 ] || die "TIMEOUT_WPT must be 1..3600"
[ "$WPT_HARNESS" = "real" ] || die "comparison runs use WPT_HARNESS=real"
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

# A newline/tab/CR in a binary path forges extra plan lines
# (a fake "preconditions ok" among them); refuse control chars.
for bin_path in "$CHROME_BIN" "$FIREFOX_BIN" "$SAFARI_BIN" "$IF_BIN"; do
  case "$bin_path" in
    *[[:cntrl:]]*) die "engine binary path contains a control character" ;;
  esac
done

sha256_file() {
  # Regular files only: hashing a FIFO/device would block forever.
  [ -f "$1" ] || { echo "not a regular file: $1" >&2; return 1; }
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

manifest_sha() {
  [ -f "$OUT_DIR/denominator-manifest.txt" ] ||
    die "run scripts/prepare-test262-wpt.sh manifest first"
  [ -f "$OUT_DIR/denominator-manifest.txt.sha256" ] ||
    die "missing $OUT_DIR/denominator-manifest.txt.sha256"
  [ ! -L "$OUT_DIR/denominator-manifest.txt" ] &&
    [ ! -L "$OUT_DIR/denominator-manifest.txt.sha256" ] ||
    die "refusing symlinked denominator manifest or sidecar"
  # -f above follows symlinks; a FIFO swapped in after it would
  # block wc/cat below forever instead of failing.
  [ -f "$OUT_DIR/denominator-manifest.txt" ] &&
    [ -f "$OUT_DIR/denominator-manifest.txt.sha256" ] ||
    die "denominator manifest or sidecar is not a regular file"
  sidecar_bytes=$(wc -c < "$OUT_DIR/denominator-manifest.txt.sha256") ||
    die "cannot size denominator sidecar"
  sidecar_bytes=$((sidecar_bytes))
  [ "$sidecar_bytes" -le 128 ] || die "denominator sidecar is oversized; regenerate it"
  recorded_line=$(cat "$OUT_DIR/denominator-manifest.txt.sha256")
  recorded=${recorded_line%% *}
  [ "$recorded_line" = "$recorded  denominator-manifest.txt" ] ||
    die "malformed denominator sidecar; regenerate it"
  case "$recorded" in
    ''|*[!0-9a-f]*) die "malformed denominator sidecar hash; regenerate it" ;;
  esac
  [ "${#recorded}" -eq 64 ] || die "malformed denominator sidecar hash; regenerate it"
  actual=$(sha256_file "$OUT_DIR/denominator-manifest.txt")
  [ "$recorded" = "$actual" ] ||
    die "denominator manifest does not match its .sha256; regenerate it"
  echo "$actual"
}

# Follow a symlink chain (bounded) so a chrome-named link to a
# Chromium binary cannot pass the name check below.
resolve_link() {
  _p="$1"; _n=0
  while [ -L "$_p" ] && [ "$_n" -lt 40 ]; do
    case "$_p" in -*) _p="./$_p" ;; esac
    _t=$(readlink "$_p") || return 1
    case "$_t" in
      /*) _p="$_t" ;;
      *) _p="$(dirname "$_p")/$_t" ;;
    esac
    _n=$((_n + 1))
  done
  [ ! -L "$_p" ] || return 1
  printf '%s\n' "$_p"
}

engine_line() {
  name="$1"
  bin="$2"
  if [ -z "$bin" ]; then
    echo "$name: not configured (set ${name}_BIN to the real browser binary)"
    return 0
  fi
  # Every engine, not just Chrome: a binary whose own name (and
  # its symlink target's name) does not name the engine is not
  # that engine, whatever variable it was configured in.
  resolved=$(resolve_link "$bin") || die "${name}_BIN symlink chain does not resolve: $bin"
  # ${var##*/}, not basename: a dash-leading name is an option to
  # basename, and the tr pipeline would mask its failure.
  bin_base=$(printf '%s' "${bin##*/}" | tr '[:upper:]' '[:lower:]') ||
    die "cannot inspect ${name}_BIN name: $bin"
  resolved_base=$(printf '%s' "${resolved##*/}" | tr '[:upper:]' '[:lower:]') ||
    die "cannot inspect resolved ${name}_BIN name: $resolved"
  case "$bin_base $resolved_base" in
    *chromium*) die "${name}_BIN names Chromium, not $name: $bin" ;;
  esac
  case "$name:$bin_base:$resolved_base" in
    CHROME:*chrome*:*|CHROME:*:*chrome*) ;;
    FIREFOX:*firefox*:*|FIREFOX:*:*firefox*) ;;
    SAFARI:*safari*:*|SAFARI:*webkit*:*|SAFARI:*:*safari*|SAFARI:*:*webkit*) ;;
    IF:*illca*:*|IF:*iftester*:*|IF:*:*illca*|IF:*:*iftester*) ;;
    *) die "${name}_BIN name does not name $name: $bin" ;;
  esac
  [ -f "$bin" ] || die "$name binary is not a regular file: $bin"
  [ -x "$bin" ] || die "$name binary not executable: $bin"
  # Capture first: $(...) inside echo masks the hash failure and
  # would print an empty sha256 on the way to "preconditions ok".
  bin_sha=$(sha256_file "$bin") || die "cannot hash $name binary: $bin"
  echo "$name: $bin sha256=$bin_sha"
  echo "$name: version must be recorded by the runner from the binary itself, not typed in"
}

check_pair() {
  # One binary cannot be two engines. Direct arguments, not a
  # "a|b" encoding: a path containing | would split wrongly and
  # could wave the same binary past as two engines.
  [ -n "$1" ] && [ -n "$2" ] || return 0
  [ "$1" != "$2" ] || die "same binary configured for two engines: $1"
  if [ -e "$1" ] && [ -e "$2" ] && [ "$1" -ef "$2" ]; then
    die "same binary file configured for two engines: $1 / $2"
  fi
  ha=$(sha256_file "$1") || die "cannot hash engine binary: $1"
  hb=$(sha256_file "$2") || die "cannot hash engine binary: $2"
  [ "$ha" != "$hb" ] || die "identical binary content for two engines: $1 / $2"
}

check_pairs() {
  check_pair "$CHROME_BIN" "$FIREFOX_BIN"
  check_pair "$CHROME_BIN" "$SAFARI_BIN"
  check_pair "$FIREFOX_BIN" "$SAFARI_BIN"
  check_pair "$IF_BIN" "$CHROME_BIN"
  check_pair "$IF_BIN" "$FIREFOX_BIN"
  check_pair "$IF_BIN" "$SAFARI_BIN"
}

check() {
  # "preconditions ok" with no engine configured would be a fake
  # success; plan mode is where missing binaries are listed.
  [ -n "$CHROME_BIN" ] || die "check requires CHROME_BIN (use plan to see what is missing)"
  [ -n "$FIREFOX_BIN" ] || die "check requires FIREFOX_BIN (use plan to see what is missing)"
  [ -n "$SAFARI_BIN" ] || die "check requires SAFARI_BIN (use plan to see what is missing)"
  [ -n "$IF_BIN" ] || die "check requires IF_BIN (use plan to see what is missing)"
  check_pairs
  sha=$(manifest_sha)
  echo "manifest sha256: $sha"
  engine_line CHROME "$CHROME_BIN"
  engine_line FIREFOX "$FIREFOX_BIN"
  engine_line SAFARI "$SAFARI_BIN"
  engine_line IF "$IF_BIN"
  python3 scripts/prepare-engine-runner.py verify-manifest "$OUT_DIR/denominator-manifest.txt" >/dev/null || die "denominator manifest is not internally consistent"
  echo "fixed conditions: jobs=$JOBS seed=$SEED sample=0 timeout_test262=${TIMEOUT_TEST262}s timeout_wpt=${TIMEOUT_WPT}s wpt_harness=$WPT_HARNESS"
  echo "preconditions ok; no browser was run"
}

plan() {
  check_pairs
  sha=$(manifest_sha)
  cat <<EOF
Other-engine comparison plan (nothing is run by this script).
Manifest sha256 gate: $sha
Fixed for every engine: jobs=$JOBS seed=$SEED sample=0,
timeout test262=${TIMEOUT_TEST262}s wpt=${TIMEOUT_WPT}s,
WPT harness=$WPT_HARNESS, real testharness, --require-preflight
equivalent. The denominator is the fetched sparse subset, never
"all of test262/WPT".

Engines (real binaries only; Chromium is not Chrome):
EOF
  engine_line CHROME "$CHROME_BIN"
  engine_line FIREFOX "$FIREFOX_BIN"
  engine_line SAFARI "$SAFARI_BIN"
  engine_line IF "$IF_BIN"
  cat <<EOF

Each runner writes one JSON file per suite:
  $OUT_DIR/test262-chrome.json   $OUT_DIR/wpt-chrome.json
  $OUT_DIR/test262-firefox.json  $OUT_DIR/wpt-firefox.json
  $OUT_DIR/test262-safari.json   $OUT_DIR/wpt-safari.json
  $OUT_DIR/test262-if.json       $OUT_DIR/wpt-if.json

Required fields in every file (checked by
scripts/check-compare-results.py, which refuses to compare
anything missing one):
  engine, suite, binary_name, binary_version, binary_sha256,
  test_data_commit, manifest_sha256, jobs, seed, sample,
  timeout_seconds, harness, started_at, load_average,
  discovered, selected, pass, fail, skip, discovery_skipped,
  error, crash, timeout,
  preflight_ok, binary_changed_during_run,
  root_changed_during_run, records_with_prelude_error
test262 files also carry pass_rate_executed and file_pass_rate;
WPT files also carry file_pass_rate_executed and
subtest_pass_rate_completed_files plus subtests_total/
subtests_passed (the checker recomputes every rate from
counts). Counts must satisfy
pass+fail+skip+error+crash+timeout = selected and
selected + discovery_skipped = discovered exactly,
with discovery_skipped reported, never folded into pass.

Per-engine runner plan and result templates:
  python3 scripts/prepare-engine-runner.py plan
  python3 scripts/prepare-engine-runner.py template chrome wpt

Gate before saying above/below any engine: identical
manifest_sha256, timeout, jobs, seed, sample and harness in
every file; preflight_ok true; binary/root unchanged during
the run; records_with_prelude_error = 0.
EOF
}

[ "$#" -le 1 ] || die "unexpected extra argument: $2"
case "$MODE" in
  check) check ;;
  plan) plan ;;
  *) die "usage: $0 [plan|check]  (no mode runs a browser)" ;;
esac
