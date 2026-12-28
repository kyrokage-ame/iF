#!/bin/sh
# Prepare a same-denominator, same-conditions test262/WPT comparison.
# This script never runs the test suites itself: it pins inputs,
# writes the denominator manifest, checks preconditions, and prints
# the exact commands to run. Running them is a separate, explicit step.
#
# Why: a pass rate is only comparable when every engine ran the same
# test files (same manifest hash), same timeout, same jobs, same
# seed, same harness mode, and skips/errors stay inside the reported
# denominator accounting. The fetched data is a sparse subset of
# test262/WPT, not the whole suites; results must say so.
set -eu
cd "$(dirname "$0")/.."
[ -f iF/ifcm.zig ] && [ ! -L iF/ifcm.zig ] && [ ! -L iF ] || { echo "refusing: this is not the iF tree (iF/ifcm.zig missing); the script was reached through a wrong or symlinked path" >&2; exit 1; }

MODE="${1-plan}"
TEST262_ROOT="${TEST262_ROOT-}"
WPT_ROOT="${WPT_ROOT-}"
IF_BIN="${IF_BIN-}"
OUT_DIR="${OUT_DIR-compat-compare}"
TMPDIR_WORK="${TMPDIR_WORK-}"
JOBS="${JOBS-4}"
SEED="${SEED-1}"
TIMEOUT_TEST262="${TIMEOUT_TEST262-5}"
TIMEOUT_WPT="${TIMEOUT_WPT-8}"
WPT_HARNESS="${WPT_HARNESS-real}"
# Pinned fetched-subset commits (tests/compat/README.md, 2026-12-22).
# Override only together with a fresh manifest; never silently.
TEST262_COMMIT="${TEST262_COMMIT-3bdf15a6e251c469fea90cc613486b84272785a7}"
WPT_COMMIT="${WPT_COMMIT-595659f65b9732f71096e7552e8a48ede484eab6}"

die() { echo "prepare-test262-wpt: $*" >&2; exit 2; }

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
case "$WPT_HARNESS" in
  real|shim) ;;
  *) die "WPT_HARNESS must be real or shim: $WPT_HARNESS" ;;
esac
[ "$JOBS" -ge 1 ] && [ "$JOBS" -le 256 ] || die "JOBS must be 1..256"
[ "$TIMEOUT_TEST262" -ge 1 ] && [ "$TIMEOUT_TEST262" -le 3600 ] || die "TIMEOUT_TEST262 must be 1..3600"
[ "$TIMEOUT_WPT" -ge 1 ] && [ "$TIMEOUT_WPT" -le 3600 ] || die "TIMEOUT_WPT must be 1..3600"
for commit in "$TEST262_COMMIT" "$WPT_COMMIT"; do
  case "$commit" in
    *[!0-9a-f]*|'') die "pinned commit is not lowercase hex: $commit" ;;
  esac
  [ "${#commit}" -eq 40 ] || die "pinned commit must be 40 hex chars: $commit"
done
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

need_roots() {
  [ -n "$TEST262_ROOT" ] || die "set TEST262_ROOT"
  [ -n "$WPT_ROOT" ] || die "set WPT_ROOT"
  [ -f "$TEST262_ROOT/harness/sta.js" ] || die "missing $TEST262_ROOT/harness/sta.js"
  [ -f "$TEST262_ROOT/harness/assert.js" ] || die "missing $TEST262_ROOT/harness/assert.js"
  [ -f "$WPT_ROOT/resources/testharness.js" ] || die "missing $WPT_ROOT/resources/testharness.js"
}

git_commit() {
  # .git may be a file (worktree/submodule), so ask git itself.
  if git -C "$1" rev-parse --git-dir >/dev/null 2>&1; then
    git -C "$1" rev-parse HEAD 2>/dev/null || echo unknown
  else
    echo "no-git"
  fi
}

check_commits() {
  # Tracked modifications make the pinned commit a lie even
  # when HEAD still names it. Untracked files are caught by the
  # manifest hash changing, and must be reviewed by hand.
  for root in "$TEST262_ROOT" "$WPT_ROOT"; do
    if git -C "$root" rev-parse --git-dir >/dev/null 2>&1; then
      git -C "$root" diff --quiet HEAD -- . ||
        die "tracked files modified under $root; commit or restore before pinning"
      git -C "$root" diff --cached --quiet ||
        die "staged changes under $root; commit or restore before pinning"
    fi
  done
  c262="$(git_commit "$TEST262_ROOT")"
  cwpt="$(git_commit "$WPT_ROOT")"
  [ "$c262" = "$TEST262_COMMIT" ] || die "test262 commit $c262 != pinned $TEST262_COMMIT (re-pin deliberately, then regenerate manifest)"
  [ "$cwpt" = "$WPT_COMMIT" ] || die "WPT commit $cwpt != pinned $WPT_COMMIT (re-pin deliberately, then regenerate manifest)"
}

# Denominator manifest: every candidate file, sorted, with content
# hash. Two runs are comparable only if their manifest hashes match.
write_manifest() {
  need_roots
  check_commits
  mkdir -p "$OUT_DIR"
  check_out_dir
  manifest="$OUT_DIR/denominator-manifest.txt"
  # File lists first, in this shell: a find/sha failure inside a
  # pipeline would otherwise be masked and produce a short
  # manifest that still looks successful. Newline-bearing file
  # names cannot be represented and are refused.
  list262="$OUT_DIR/.test262-files.tmp"
  listwpt="$OUT_DIR/.wpt-files.tmp"
  # Predictable temp/manifest names: a planted symlink must not
  # redirect manifest writes outside OUT_DIR.
  for target in "$list262" "$list262.raw" "$list262.raw.sorted" \
      "$listwpt" "$listwpt.raw" "$listwpt.raw.sorted" \
      "$manifest" "$manifest.tmp" "$manifest.sha256" \
      "$manifest.sha256.tmp"; do
    [ -L "$target" ] && die "refusing symlinked manifest path: $target"
    # A planted FIFO at a predictable temp name blocks the shell
    # redirect that writes it, hanging manifest generation.
    if [ -e "$target" ] && [ ! -f "$target" ]; then
      die "refusing non-regular manifest path: $target"
    fi
  done
  # Symlinked test files would silently shrink the denominator
  # under -type f; refuse instead of excluding them quietly.
  # Capture find itself, not a pipeline: wc would mask a find
  # failure and report zero links in an unscanned tree.
  links262_list=$(cd "$TEST262_ROOT" && find test harness -type l) ||
    die "cannot scan test262 root for symlinks"
  linkswpt_list=$(cd "$WPT_ROOT" && find . -type l -not -path './.git/*') ||
    die "cannot scan WPT root for symlinks"
  [ -z "$links262_list" ] && [ -z "$linkswpt_list" ] ||
    die "symlinked files under test roots; resolve them before pinning the denominator"
  # Remove before redirecting: truncating an existing temp
  # file in place writes through a planted hard link.
  rm -f "$list262.raw" "$list262.raw.sorted" "$listwpt.raw" \
    "$listwpt.raw.sorted" "$manifest.tmp" "$manifest.sha256.tmp"
  (cd "$TEST262_ROOT" && find test harness -type f) > "$list262.raw"
  (cd "$WPT_ROOT" && find . -type f -not -path './.git/*' -not -path './.git') > "$listwpt.raw"
  # Space/control in a name cannot survive the space-separated
  # manifest format; refuse at generation, not at verify time.
  for raw in "$list262.raw" "$listwpt.raw"; do
    # grep exit >1 is an error, not "no match": treating it as a
    # pass would pin names the manifest format cannot represent.
    grep_status=0; grep -q '[[:space:]]' "$raw" || grep_status=$?
    if [ "$grep_status" -eq 0 ]; then
      die "file name with whitespace under a test root cannot be pinned"
    elif [ "$grep_status" -ne 1 ]; then
      die "cannot scan $raw for whitespace names"
    fi
    grep_status=0; grep -q '\\' "$raw" || grep_status=$?
    if [ "$grep_status" -eq 0 ]; then
      die "file name with backslash under a test root cannot be pinned"
    elif [ "$grep_status" -ne 1 ]; then
      die "cannot scan $raw for backslash names"
    fi
    grep_status=0; grep -qE '(^|/)-|(^|/)\.\.(/|$)|/\.(/|$)|^\.$' "$raw" || grep_status=$?
    if [ "$grep_status" -eq 0 ]; then
      die "file name with dash/dot segment under a test root cannot be pinned"
    elif [ "$grep_status" -ne 1 ]; then
      die "cannot scan $raw for dash/dot names"
    fi
  done
  for raw in "$list262.raw" "$listwpt.raw"; do
    LC_ALL=C sort "$raw" > "$raw.sorted"
    mv "$raw.sorted" "$raw"
  done
  mv "$list262.raw" "$list262"
  mv "$listwpt.raw" "$listwpt"
  listed262=$(wc -l < "$list262") || die "cannot count test262 files"
  listed262=$((listed262))
  listedwpt=$(wc -l < "$listwpt") || die "cannot count WPT files"
  listedwpt=$((listedwpt))
  [ "$listed262" -ge 1 ] && [ "$listedwpt" -ge 1 ] ||
    die "a suite has zero files; refusing to pin an empty denominator"
  {
    echo "# iF test262/WPT denominator manifest (sparse subsets, not full suites)"
    echo "# test262_commit=$TEST262_COMMIT"
    echo "# wpt_commit=$WPT_COMMIT"
    echo "# jobs=$JOBS seed=$SEED timeout_test262=$TIMEOUT_TEST262 timeout_wpt=$TIMEOUT_WPT wpt_harness=$WPT_HARNESS sample=0"
    while IFS= read -r f; do
      printf 'test262 %s ' "$f"
      (cd "$TEST262_ROOT" && sha256_file "$f") || die "cannot hash $TEST262_ROOT/$f"
    done < "$list262"
    while IFS= read -r f; do
      printf 'wpt %s ' "${f#./}"
      (cd "$WPT_ROOT" && sha256_file "$f") || die "cannot hash $WPT_ROOT/$f"
    done < "$listwpt"
  } > "$manifest.tmp"
  # The manifest must account for every listed file.
  listed=$((listed262 + listedwpt))
  recorded=$(grep -cE '^(test262|wpt) ' "$manifest.tmp") ||
    die "cannot count manifest entries"
  rm -f "$list262" "$listwpt"
  [ "$listed" -eq "$recorded" ] ||
    die "manifest lists $recorded of $listed files (newline in a file name?)"
  # Count from the temp manifest: dying after the mv would leave
  # a replaced manifest behind a failed run.
  count262=$(grep -c '^test262 ' "$manifest.tmp") || die "cannot count test262 entries"
  countwpt=$(grep -c '^wpt ' "$manifest.tmp") || die "cannot count WPT entries"
  [ "$count262" -eq "$listed262" ] && [ "$countwpt" -eq "$listedwpt" ] ||
    die "manifest entry counts do not match the file lists"
  manifest_sha=$(sha256_file "$manifest.tmp") ||
    die "cannot hash the new manifest"
  printf '%s  %s\n' "$manifest_sha" "${manifest##*/}" > "$manifest.sha256.tmp"
  mv "$manifest.tmp" "$manifest"
  mv "$manifest.sha256.tmp" "$manifest.sha256"
  echo "manifest: $manifest"
  cat "$manifest.sha256"
  echo "test262 files: $count262"
  echo "wpt files: $countwpt"
}

check() {
  need_roots
  check_commits
  [ -n "$IF_BIN" ] || die "set IF_BIN to the iFTester/illca binary under test"
  case "$IF_BIN" in
    *[[:cntrl:]]*) die "IF_BIN contains a control character" ;;
  esac
  if_base=$(printf '%s' "${IF_BIN##*/}" | tr '[:upper:]' '[:lower:]') ||
    die "cannot inspect IF_BIN name: $IF_BIN"
  case "$if_base" in
    *illca*|*iftester*) ;;
    *) die "IF_BIN name does not name illca/iFTester: $IF_BIN" ;;
  esac
  [ ! -L "$IF_BIN" ] || die "IF_BIN is a symlink; name the real iFTester/illca binary: $IF_BIN"
  [ -f "$IF_BIN" ] || die "IF_BIN is not a regular file: $IF_BIN"
  [ -x "$IF_BIN" ] || die "IF_BIN not executable: $IF_BIN"
  [ -n "$TMPDIR_WORK" ] || die "set TMPDIR_WORK to a real-disk tmp dir (tmpfs fills up)"
  # "preconditions ok" for a tmp dir that does not exist (or is a
  # symlink into somewhere else) is a fake success.
  [ -d "$TMPDIR_WORK" ] || die "TMPDIR_WORK is not an existing directory: $TMPDIR_WORK"
  _p="$TMPDIR_WORK"
  while [ -n "$_p" ] && [ "$_p" != "." ] && [ "$_p" != "/" ]; do
    [ -L "$_p" ] && die "refusing symlinked TMPDIR_WORK component: $_p"
    case "$_p" in */*) _p="${_p%/*}" ;; *) break ;; esac
  done
  [ "$WPT_HARNESS" = "real" ] || die "comparison runs use WPT_HARNESS=real (shim is a separate measurement)"
  command -v python3 >/dev/null || die "python3 not found"
  [ -f tests/compat/run_compat.py ] || die "tests/compat/run_compat.py missing"
  [ -f "$OUT_DIR/denominator-manifest.txt.sha256" ] || die "run '$0 manifest' first"
  [ ! -L "$OUT_DIR/denominator-manifest.txt" ] &&
    [ ! -L "$OUT_DIR/denominator-manifest.txt.sha256" ] ||
    die "refusing symlinked denominator manifest or sidecar"
  [ -f "$OUT_DIR/denominator-manifest.txt" ] &&
    [ -f "$OUT_DIR/denominator-manifest.txt.sha256" ] ||
    die "denominator manifest or sidecar is not a regular file"
  sidecar_bytes=$(wc -c < "$OUT_DIR/denominator-manifest.txt.sha256") ||
    die "cannot size denominator sidecar"
  sidecar_bytes=$((sidecar_bytes))
  [ "$sidecar_bytes" -le 128 ] || die "denominator sidecar is oversized; regenerate it"
  recorded_line=$(cat "$OUT_DIR/denominator-manifest.txt.sha256")
  recorded_sha=${recorded_line%% *}
  [ "$recorded_line" = "$recorded_sha  denominator-manifest.txt" ] ||
    die "malformed denominator sidecar; regenerate it"
  case "$recorded_sha" in
    ''|*[!0-9a-f]*) die "malformed denominator sidecar hash; regenerate it" ;;
  esac
  [ "${#recorded_sha}" -eq 64 ] || die "malformed denominator sidecar hash; regenerate it"
  actual_sha="$(sha256_file "$OUT_DIR/denominator-manifest.txt")"
  [ "$recorded_sha" = "$actual_sha" ] ||
    die "denominator manifest does not match its .sha256; regenerate it"
  grep -q "^# test262_commit=$TEST262_COMMIT\$" "$OUT_DIR/denominator-manifest.txt" ||
    die "manifest was generated for a different test262 commit"
  grep -q "^# wpt_commit=$WPT_COMMIT\$" "$OUT_DIR/denominator-manifest.txt" ||
    die "manifest was generated for a different WPT commit"
  grep -q "^# jobs=$JOBS seed=$SEED timeout_test262=$TIMEOUT_TEST262 timeout_wpt=$TIMEOUT_WPT wpt_harness=$WPT_HARNESS sample=0\$" "$OUT_DIR/denominator-manifest.txt" ||
    die "manifest was generated with different jobs/seed/timeout/harness; regenerate it"
  python3 scripts/prepare-engine-runner.py verify-manifest "$OUT_DIR/denominator-manifest.txt" >/dev/null ||
    die "denominator manifest is not internally consistent"
  echo "preconditions ok; binary sha256:"
  sha256_file "$IF_BIN"
  echo "manifest sha256:"
  cat "$OUT_DIR/denominator-manifest.txt.sha256"
}

plan() {
  cat <<EOF
Same-conditions comparison plan (nothing is run by this script).

Fixed for every engine: manifest hash from '$0 manifest',
jobs=$JOBS seed=$SEED sample=0 (no sampling),
timeout test262=${TIMEOUT_TEST262}s wpt=${TIMEOUT_WPT}s,
WPT harness=$WPT_HARNESS, --require-preflight.
Denominator is the fetched sparse subset, never "all of test262/WPT".
Skip, discovery_skipped, error and crash counts stay in the report;
a rate over executed-only must be labelled as such.

1) iF (exact commands, run manually when approved):
python3 tests/compat/run_compat.py wpt --root "\$WPT_ROOT" --bin "\$IF_BIN" \\
  --tmpdir "\$TMPDIR_WORK" --sample 0 --jobs $JOBS --timeout $TIMEOUT_WPT \\
  --wpt-harness $WPT_HARNESS --require-preflight \\
  --out "$OUT_DIR/wpt-if.json"
python3 tests/compat/run_compat.py test262 --root "\$TEST262_ROOT" --bin "\$IF_BIN" \\
  --tmpdir "\$TMPDIR_WORK" --sample 0 --jobs $JOBS --timeout $TIMEOUT_TEST262 \\
  --require-preflight --out "$OUT_DIR/test262-if.json"

2) Chrome / Firefox / Safari: scripts/prepare-other-engines.sh
   and scripts/prepare-engine-runner.py plan (runner plan,
   result templates, manifest verification; runs nothing).
   plan|check records the engine binaries and the result contract;
   scripts/check-compare-results.py enforces the gate below.
   Same manifest files, same timeouts,
   same jobs/seed where the runner supports them, real testharness.
   Their runners must emit, per suite: discovered, selected, pass,
   fail, skip, discovery_skipped, error, crash, timeout counts,
   binary name+version+sha256, test-data commit, manifest sha256,
   jobs, seed, timeout, harness mode, start time, load average.
   A result missing any of these is not comparable; do not merge it.

3) Comparison gate (all must hold before saying "above/below"):
   - identical denominator-manifest sha256 for every engine
   - identical timeout/jobs/seed/harness/sample settings
   - preflight ok, binary_changed_during_run=false,
     root_changed_during_run=false, records_with_prelude_error=0
   - same headline metric per suite (test262: record pass_rate_executed
     and file_pass_rate; WPT: file pass_rate_executed and
     subtest_pass_rate_completed_files with
     subtests_total/subtests_passed; rates recomputed)
EOF
}

[ "$#" -le 1 ] || die "unexpected extra argument: $2"
case "$MODE" in
  manifest) write_manifest ;;
  check) check ;;
  plan) plan ;;
  *) die "usage: $0 [manifest|check|plan]  (no mode runs the suites)" ;;
esac
