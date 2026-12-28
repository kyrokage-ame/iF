#!/usr/bin/env python3
"""Prepare Chrome/Firefox/Safari runners for the test262/WPT
same-conditions comparison. This script never runs a browser or
a test: it prints the per-engine runner plan, emits result-JSON
templates in the contract shape, and can verify that a
denominator manifest is internally consistent.

The actual runners still have to be built and run in the
verification phase; nothing here produces a pass rate.
"""
import hashlib
import json
import os
import pathlib
import re
import stat
import sys

ENGINES = {
    "chrome": {
        "binary_env": "CHROME_BIN",
        "note": "real Google Chrome only; Chromium results are "
                "rejected by check-compare-results.py",
        "driver": "chromedriver matching the Chrome major version, "
                  "or DevTools protocol; record both versions",
        "flags": "--headless=new --disable-gpu --no-first-run "
                 "--user-data-dir=<fresh tmp profile per job>",
    },
    "firefox": {
        "binary_env": "FIREFOX_BIN",
        "note": "release Firefox; record version from the binary",
        "driver": "geckodriver matching the Firefox version",
        "flags": "-headless -profile <fresh tmp profile per job>",
    },
    "safari": {
        "binary_env": "SAFARI_BIN",
        "note": "Safari on macOS only; safaridriver ships with it",
        "driver": "safaridriver (enable remote automation first)",
        "flags": "no headless mode; run on a quiet desktop session",
    },
    "if": {
        "binary_env": "IF_BIN",
        "note": "iFTester/illca binary under test",
        "driver": "tests/compat/run_compat.py (existing runner)",
        "flags": "--sample 0 --require-preflight (see plan)",
    },
}

REQUIRED = [
    "engine", "suite", "binary_name", "binary_version", "binary_sha256",
    "test_data_commit", "manifest_sha256", "jobs", "seed", "sample",
    "timeout_seconds", "harness", "started_at", "load_average",
    "discovered", "selected", "pass", "fail", "skip",
    "discovery_skipped", "error", "crash", "timeout",
    "preflight_ok", "binary_changed_during_run",
    "root_changed_during_run", "records_with_prelude_error",
]
SUITE_FIELDS = {
    "test262": ["pass_rate_executed", "file_pass_rate"],
    "wpt": ["file_pass_rate_executed",
            "subtest_pass_rate_completed_files",
            "subtests_total", "subtests_passed"],
}


def plan():
    print("Other-engine runner plan (nothing is run by this script).")
    print()
    print("Shared rules for every runner:")
    print("- Denominator: compat-compare/denominator-manifest.txt")
    print("  (sparse subsets, never 'all of test262/WPT'); the")
    print("  manifest sha256 goes into every result file.")
    print("- Fixed: sample=0, same jobs/seed/timeout per suite,")
    print("  WPT real testharness, preflight before the run,")
    print("  binary and test root hashed before and after.")
    print("- Classification: every selected test ends as exactly")
    print("  one of pass/fail/skip/error/crash/timeout; discovery")
    print("  exclusions are discovery_skipped, never pass. The")
    print("  gate requires selected+discovery_skipped=discovered")
    print("  and pass+fail+skip+error+crash+timeout=selected.")
    print("- test262: run each file with harness/sta.js +")
    print("  harness/assert.js and the file's frontmatter")
    print("  includes/flags (onlyStrict, module, async via")
    print("  $DONE); a harness/prelude error is error, not fail.")
    print("- WPT: serve the tree (wptserve or equivalent static")
    print("  server with the manifest's exact files), load each")
    print("  test page, collect testharness results; subtests of")
    print("  a timed-out file are timeout, not skip.")
    print("- Rates are recomputed from counts by the checker:")
    print("  pass_rate_executed = pass/(selected-skip),")
    print("  file_pass_rate = pass/selected, WPT subtest rate =")
    print("  subtests_passed/subtests_total (both recorded).")
    print("- Fresh profile/tmp dir per job; no network beyond the")
    print("  local WPT server; record load average at start.")
    print("- Per-test records (runner-internal, one JSON object")
    print("  per selected test, kept next to the summary):")
    print("  {suite, path, sha256, status, duration_ms,")
    print("   exit_code, signal, stderr_tail_sha256,")
    print("   subtests_total, subtests_passed (WPT only)}.")
    print("  status is exactly one of pass/fail/skip/error/")
    print("  crash/timeout; summary counts are recomputed from")
    print("  records, never incremented separately, and the")
    print("  record path set must equal the manifest selection.")
    print("- Sharding: sort manifest paths, assign round-robin")
    print("  by (seed, index) so every engine shards identically;")
    print("  a dead worker's shard is rerun whole, not merged")
    print("  partially. Timeout kills the process group; a")
    print("  signal death is crash, a harness/prelude failure")
    print("  is error, an assertion failure is fail.")
    print("- Preflight: binary sha256 + version, manifest sha256,")
    print("  test-data commit, one known-pass and one known-fail")
    print("  probe per suite before the run; any probe surprise")
    print("  aborts with preflight_ok=false and no rates.")
    print()
    for name, info in ENGINES.items():
        print(f"{name}: set {info['binary_env']} to the real binary")
        print(f"  {info['note']}")
        print(f"  driver: {info['driver']}")
        print(f"  flags: {info['flags']}")
    print()
    print("Result files: compat-compare/<suite>-<engine>.json,")
    print("checked by scripts/check-compare-results.py before any")
    print("above/below claim. Templates: this script, mode template.")
    return 0


def template(engine, suite):
    if engine not in ENGINES or suite not in SUITE_FIELDS:
        print("usage: prepare-engine-runner.py template "
              "<chrome|firefox|safari|if> <test262|wpt>", file=sys.stderr)
        return 2
    data = {field: None for field in REQUIRED + SUITE_FIELDS[suite]}
    data["engine"] = engine
    data["suite"] = suite
    data["sample"] = 0
    data["harness"] = "real"
    print(json.dumps(data, indent=2, sort_keys=True))
    return 0


def read_bounded(path, limit):
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
                 | getattr(os, "O_NOFOLLOW", 0))
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size > limit:
            return None
        chunks = []
        total = 0
        while True:
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            total += len(chunk)
            if total > limit:
                return None
            chunks.append(chunk)
        after = os.fstat(fd)
        if (after.st_size, after.st_mtime_ns, after.st_ino) != \
                (info.st_size, info.st_mtime_ns, info.st_ino) \
                or total != info.st_size:
            return None
        return b"".join(chunks)
    finally:
        os.close(fd)


def verify_manifest(path):
    if not path:
        print("PROBLEM: manifest path is empty")
        return 1
    # A symlinked ancestor redirects the read exactly like a
    # symlinked manifest; relative paths are tree contracts, so
    # every component is checked (absolute paths are explicit).
    if not os.path.isabs(path):
        parts = pathlib.Path(path).parts
        for i in range(1, len(parts)):
            if os.path.islink(os.path.join(*parts[:i])):
                print(f"PROBLEM: manifest ancestor is a symlink: {path}")
                return 1
    if any(ord(c) < 0x20 or ord(c) == 0x7f for c in path):
        print(f"PROBLEM: manifest path contains control characters: {path!r}")
        return 1
    manifest = pathlib.Path(path)
    if manifest.is_symlink():
        print(f"PROBLEM: manifest is a symlink: {path}")
        return 1
    if not manifest.is_file():
        print(f"missing manifest: {path}", file=sys.stderr)
        return 2
    try:
        raw = read_bounded(manifest, 64 * 1024 * 1024)
    except OSError:
        raw = None
    if raw is None:
        print("PROBLEM: manifest unreadable, not regular, over 64MB, or changed while reading")
        return 1
    if b"\r" in raw:
        problems_early = ["manifest contains CR line endings"]
    else:
        problems_early = []
    if raw and not raw.endswith(b"\n"):
        problems_early.append("manifest does not end with a newline")
    try:
        lines = raw.decode("utf-8").splitlines()
    except UnicodeDecodeError:
        print("PROBLEM: manifest is not valid UTF-8")
        return 1
    counts = {"test262": 0, "wpt": 0}
    seen = set()
    problems = list(problems_early)
    want_headers = [
        "# iF test262/WPT denominator manifest "
        "(sparse subsets, not full suites)"]
    got_headers = []
    headers = {}
    last_key = None
    seen_entry = False
    if len(lines) > 1_000_000:
        problems.append("manifest over 1,000,000 lines")
    for line in lines:
        if line.startswith("#"):
            got_headers.append(line)
            if seen_entry:
                problems.append("manifest header line after entries")
            body = line[1:].strip()
            if "=" in body:
                key, _, value = body.partition("=")
                key = key.strip()
                if key not in ("test262_commit", "wpt_commit", "jobs"):
                    problems.append(f"unknown manifest header {key!r}")
                headers.setdefault(key, []).append(value.strip())
            continue
        if not line:
            problems.append("blank line in manifest")
            continue
        parts = line.split(" ")
        if len(parts) != 3 or parts[0] not in counts:
            problems.append(f"bad manifest line: {line[:80]}")
            continue
        seen_entry = True
        suite, name, digest = parts
        # Same rule the generator enforces: no dash/dot segment
        # anywhere, or a later runner could read a segment as an
        # option or a parent hop the manifest never pinned.
        if (len(name) > 1024
                or any(seg.startswith("-") or seg in (".", "..")
                       for seg in name.split("/"))
                or name.endswith("/") or name.startswith("/")
                or "\\" in name or "//" in name
                or any(ord(c) <= 0x20 or ord(c) == 0x7f for c in name)):
            problems.append(f"unsafe manifest path: {name[:80]}")
        key = (suite, name)
        if last_key is not None and key < last_key:
            problems.append(f"manifest entries out of order at {suite} {name}")
        last_key = key
        if len(digest) != 64 or any(c not in "0123456789abcdef" for c in digest):
            problems.append(f"bad sha256 in manifest line: {line[:80]}")
        if (suite, name) in seen:
            problems.append(f"duplicate manifest entry: {suite} {name}")
        seen.add((suite, name))
        counts[suite] += 1
    if (len(got_headers) != 4 or got_headers[0] != want_headers[0]
            or not got_headers[1].startswith("# test262_commit=")
            or not got_headers[2].startswith("# wpt_commit=")
            or not got_headers[3].startswith("# jobs=")):
        problems.append(
            "manifest headers are not exactly the four generated "
            "lines (title, test262_commit, wpt_commit, jobs)")
    sha = hashlib.sha256(raw).hexdigest()
    jobs_values = headers.get("jobs", [])
    knob = re.fullmatch(
        r"([1-9][0-9]{0,2}) seed=(0|[1-9][0-9]{0,3}) "
        r"timeout_test262=([1-9][0-9]{0,3}) "
        r"timeout_wpt=([1-9][0-9]{0,3}) "
        r"wpt_harness=(real|shim) sample=0",
        jobs_values[0] if len(jobs_values) == 1 else "")
    if knob and (int(knob.group(1)) > 256
                 or int(knob.group(3)) > 3600
                 or int(knob.group(4)) > 3600):
        problems.append(
            "manifest jobs/timeout outside the comparison gate ranges")
    if (len(jobs_values) != 1 or not re.fullmatch(
            r"[1-9][0-9]{0,2} seed=(0|[1-9][0-9]{0,3}) "
            r"timeout_test262=[1-9][0-9]{0,3} "
            r"timeout_wpt=[1-9][0-9]{0,3} "
            r"wpt_harness=(real|shim) sample=0", jobs_values[0])):
        problems.append(
            "manifest jobs header missing, duplicated, or malformed")
    for key in ("test262_commit", "wpt_commit"):
        values = headers.get(key, [])
        if len(values) != 1 or len(values[0]) != 40 or any(
                c not in "0123456789abcdef" for c in values[0]):
            problems.append(f"manifest header {key} missing or not a commit")
    sidecar = pathlib.Path(str(manifest) + ".sha256")
    if sidecar.is_symlink():
        problems.append("sidecar is a symlink")
    elif sidecar.is_file():
        try:
            sidecar_raw = read_bounded(sidecar, 4096)
            if sidecar_raw is None:
                raise OSError("sidecar not regular, over 4KB, or changed")
            text = sidecar_raw.decode("utf-8")
        except (OSError, UnicodeDecodeError):
            text = ""
            problems.append("sidecar is not readable UTF-8")
        fields = text.split()
        if len(fields) != 2 or text != f"{fields[0] if fields else ''}  {fields[1] if len(fields) > 1 else ''}\n":
            problems.append("sidecar must be exactly '<sha256>  <path>\\n'")
        elif fields[0] != sha:
            problems.append("manifest does not match its .sha256 sidecar")
        elif fields[1] != manifest.name:
            problems.append("sidecar path must be exactly the manifest name")
    else:
        problems.append("missing .sha256 sidecar next to manifest")
    print(f"manifest sha256: {sha}")
    print(f"test262 files: {counts['test262']}  wpt files: {counts['wpt']}")
    if counts["test262"] == 0 or counts["wpt"] == 0:
        problems.append("a suite has zero files in the manifest")
    for problem in problems:
        print(f"PROBLEM: {problem}")
    return 1 if problems else 0


def main(argv):
    mode = argv[1] if len(argv) > 1 else "plan"
    if mode == "plan" and len(argv) <= 2:
        return plan()
    if mode == "template" and len(argv) == 4:
        return template(argv[2], argv[3])
    if mode == "verify-manifest" and len(argv) <= 3:
        path = argv[2] if len(argv) > 2 else "compat-compare/denominator-manifest.txt"
        return verify_manifest(path)
    print("usage: prepare-engine-runner.py "
          "[plan|template ENGINE SUITE|verify-manifest [PATH]]",
          file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except BrokenPipeError:
        sys.exit(1)
