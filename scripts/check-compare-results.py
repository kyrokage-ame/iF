#!/usr/bin/env python3
"""Refuse to compare test262/WPT results that are not same-conditions.

Reads result JSON files produced by the iF runner and the
Chrome/Firefox/Safari runners (contract: prepare-other-engines.sh)
and checks the comparison gate. It runs no tests and computes no
headline rate of its own; it only verifies that every file carries
the required fields and that the fixed conditions match.
"""
import datetime
import json
import os
import math
import re
import sys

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
FIXED = ["manifest_sha256", "jobs", "seed", "sample",
         "timeout_seconds", "harness", "test_data_commit"]
ENGINES = {"if", "chrome", "firefox", "safari"}
# Same-conditions numeric bounds (decided L13): engines in one
# suite must start within a day of each other, and their load
# averages must agree within the larger of 2.0 absolute or half
# the smaller load. Outside that, machine state, not the
# engine, can explain a difference.
MAX_STARTED_SPREAD_SECONDS = 24 * 3600
MAX_LOAD_DIFF_ABSOLUTE = 2.0
MAX_LOAD_DIFF_RELATIVE = 0.5
# binary_name must name the real engine; Chromium is not Chrome.
BINARY_HINTS = {
    "chrome": ("chrome",),
    "firefox": ("firefox",),
    "safari": ("safari", "webkit"),
    "if": ("if", "illca", "fin", "iftester"),
}


def binary_names_engine(engine, binary_name):
    # Token match on the basename: substring hints let "swift"
    # pass as iF and contrived names pass as Chrome/Firefox.
    base = str(binary_name).replace("\\", "/").rsplit("/", 1)[-1].lower()
    tokens = [t for t in re.split(r"[^a-z0-9]+", base) if t]
    if engine == "if" and "iftester" in tokens:
        return True
    return any(hint in tokens for hint in BINARY_HINTS[engine])
COUNT_FIELDS = ["discovered", "selected", "pass", "fail", "skip",
                "discovery_skipped", "error", "crash", "timeout"]


def _no_duplicates(pairs):
    obj = {}
    for key, value in pairs:
        if key in obj:
            raise ValueError(f"duplicate JSON key {key!r}")
        obj[key] = value
    return obj


def load(path):
    # O_NONBLOCK + fstat: a FIFO/device swapped in for a result
    # file must fail, not block the gate forever, and the size
    # bound is checked on the opened file, not a racy path stat.
    # O_NOFOLLOW: a symlinked result file is not the runner's own
    # output file, however plausible its contents look.
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
                 | getattr(os, "O_NOFOLLOW", 0))
    try:
        import stat as stat_mod
        info = os.fstat(fd)
        if not stat_mod.S_ISREG(info.st_mode):
            raise ValueError(f"{path}: result file is not a regular file")
        if info.st_size > 16 * 1024 * 1024:
            raise ValueError(f"{path}: result file over 16MB")
        chunks = []
        total = 0
        while total <= 16 * 1024 * 1024:
            chunk = os.read(fd, min(1024 * 1024,
                                    16 * 1024 * 1024 + 1 - total))
            if not chunk:
                break
            chunks.append(chunk)
            total += len(chunk)
        raw = b"".join(chunks)
        if len(raw) > 16 * 1024 * 1024:
            raise ValueError(f"{path}: result file over 16MB")
        after = os.fstat(fd)
        if ((after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns)
                != (info.st_dev, info.st_ino, info.st_size,
                    info.st_mtime_ns)
                or len(raw) != info.st_size):
            raise ValueError(f"{path}: result file changed while reading")
    finally:
        os.close(fd)
    import io
    with io.StringIO(raw.decode("utf-8")) as fh:
        # parse_constant rejects NaN/Infinity, which Python's
        # json otherwise accepts and comparisons then wave past.
        data = json.load(fh, object_pairs_hook=_no_duplicates,
                         parse_constant=lambda name: (_ for _ in ()).throw(
                             ValueError(f"non-JSON constant {name}")))
    if not isinstance(data, dict):
        raise ValueError(f"{path}: top level is not a JSON object")
    return data


def check_one(path, data):
    problems = []
    for field in REQUIRED:
        if field not in data:
            problems.append(f"{path}: missing field {field}")
    suite = data.get("suite")
    if suite not in SUITE_FIELDS:
        problems.append(f"{path}: suite must be test262 or wpt, got {suite!r}")
        return problems
    for field in SUITE_FIELDS[suite]:
        if field not in data:
            problems.append(f"{path}: missing field {field}")
    extra = sorted(set(data) - set(REQUIRED) - set(SUITE_FIELDS[suite]))
    if extra:
        problems.append(f"{path}: unknown field(s) {extra} (contract drift)")
    for field in COUNT_FIELDS:
        value = data.get(field)
        if (not isinstance(value, int) or isinstance(value, bool)
                or value < 0 or value > 10_000_000):
            problems.append(
                f"{path}: {field} must be an integer 0..10000000")
    if not problems:
        accounted = (data["pass"] + data["fail"] + data["skip"] +
                     data["error"] + data["crash"] + data["timeout"])
        # Every selected test must be classified exactly once and
        # every discovered test either selected or discovery-
        # skipped: unaccounted tests make rates incomparable.
        if accounted != data["selected"]:
            problems.append(
                f"{path}: pass+fail+skip+error+crash+timeout "
                f"({accounted}) != selected ({data['selected']})")
        if data["selected"] + data["discovery_skipped"] != data["discovered"]:
            problems.append(
                f"{path}: selected+discovery_skipped "
                f"({data['selected'] + data['discovery_skipped']}) "
                f"!= discovered ({data['discovered']})")
        if data["discovered"] == 0:
            problems.append(f"{path}: discovered is 0 (empty denominator)")
        if data["selected"] == 0:
            problems.append(f"{path}: selected is 0 (nothing compared)")
        if data["selected"] - data["skip"] <= 0:
            problems.append(
                f"{path}: no executed tests (selected-skip <= 0)")
    if data.get("preflight_ok") is not True:
        problems.append(f"{path}: preflight_ok is not true")
    if data.get("binary_changed_during_run") is not False:
        problems.append(f"{path}: binary changed during run")
    if data.get("root_changed_during_run") is not False:
        problems.append(f"{path}: test root changed during run")
    # Strict int identity: 0.0 and False both == 0 in Python and
    # must not wave a non-integer field through the gate.
    prelude = data.get("records_with_prelude_error")
    if not isinstance(prelude, int) or isinstance(prelude, bool) or prelude != 0:
        problems.append(f"{path}: records_with_prelude_error is not integer 0")
    sample = data.get("sample")
    if not isinstance(sample, int) or isinstance(sample, bool) or sample != 0:
        problems.append(f"{path}: sample must be integer 0 for comparison runs")
    sha = data.get("manifest_sha256")
    if not isinstance(sha, str) or not re.fullmatch(r"[0-9a-f]{64}", sha):
        problems.append(f"{path}: manifest_sha256 is not a sha256 hex string")
    binary_sha = data.get("binary_sha256")
    if not isinstance(binary_sha, str) or not re.fullmatch(r"[0-9a-f]{64}", binary_sha):
        problems.append(f"{path}: binary_sha256 is not a sha256 hex string")
    commit = data.get("test_data_commit")
    if not isinstance(commit, str) or not re.fullmatch(r"[0-9a-f]{40}", commit):
        problems.append(f"{path}: test_data_commit is not a 40-hex commit")
    engine = data.get("engine")
    if engine not in ENGINES:
        problems.append(f"{path}: engine must be one of {sorted(ENGINES)}, got {engine!r}")
    elif (not isinstance(data.get("binary_name"), str)
          or not data["binary_name"] or len(data["binary_name"]) > 512
          or any(ord(c) < 0x20 or ord(c) == 0x7f
                 for c in data["binary_name"])):
        problems.append(
            f"{path}: binary_name must be a short printable string")
    else:
        binary_name = data["binary_name"].lower()
        if "chromium" in binary_name and engine == "chrome":
            problems.append(f"{path}: Chromium is not Chrome")
        elif not binary_names_engine(engine, data.get("binary_name", "")):
            problems.append(
                f"{path}: binary_name {data.get('binary_name')!r} does not "
                f"name engine {engine!r}")
    version = data.get("binary_version")
    if (not isinstance(version, str) or not version or len(version) > 256
            or any(ord(c) < 0x20 or ord(c) == 0x7f for c in version)):
        problems.append(
            f"{path}: binary_version must be a short printable string")
    elif engine == "chrome" and "chromium" in data["binary_version"].lower():
        problems.append(f"{path}: Chromium is not Chrome (binary_version)")
    elif engine == "if" and "v0.1a1" not in data["binary_version"]:
        problems.append(
            f"{path}: iF binary_version must name v0.1a1, "
            f"got {data['binary_version']!r}")
    for field in ("jobs", "timeout_seconds"):
        value = data.get(field)
        if not isinstance(value, int) or isinstance(value, bool) or value < 1:
            problems.append(f"{path}: {field} must be a positive integer")
    seed = data.get("seed")
    if (not isinstance(seed, int) or isinstance(seed, bool)
            or seed < 0 or seed > 2**63 - 1):
        problems.append(f"{path}: seed must be an integer 0..2^63-1")
    if isinstance(data.get("jobs"), int) and data["jobs"] > 256:
        problems.append(f"{path}: jobs {data['jobs']} is implausible (>256)")
    if isinstance(data.get("timeout_seconds"), int) and data["timeout_seconds"] > 3600:
        problems.append(f"{path}: timeout_seconds implausible (>3600)")
    if data.get("harness") not in ("real", "shim"):
        problems.append(f"{path}: harness must be real or shim")
    if suite == "wpt" and data.get("harness") != "real":
        problems.append(f"{path}: WPT comparison runs use the real harness")
    load = data.get("load_average")
    # Bound before isfinite: math.isfinite(10**400) raises
    # OverflowError, crashing the gate instead of refusing.
    if (not isinstance(load, (int, float)) or isinstance(load, bool)
            or load < 0 or load > 1024
            or (isinstance(load, float) and not math.isfinite(load))):
        problems.append(f"{path}: load_average must be a finite number 0..1024")
    started = data.get("started_at")
    try:
        if (not isinstance(started, str) or len(started) > 64
                or not re.fullmatch(
                    r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}"
                    r"(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})", started)):
            raise ValueError("not canonical ISO-8601 with timezone")
        text = started
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        parsed = datetime.datetime.fromisoformat(text)
        if parsed.tzinfo is None:
            problems.append(f"{path}: started_at has no timezone: {started!r}")
        elif parsed.year < 2020 or parsed > (
                datetime.datetime.now(datetime.timezone.utc)
                + datetime.timedelta(days=1)):
            problems.append(
                f"{path}: started_at outside plausible range: {started!r}")
    except ValueError:
        problems.append(f"{path}: started_at is not ISO-8601: {started!r}")
    for field in SUITE_FIELDS[suite]:
        if field.startswith("subtests_"):
            continue
        value = data.get(field)
        if value is not None and (not isinstance(value, (int, float))
                                  or isinstance(value, bool)
                                  or not 0.0 <= value <= 1.0):
            problems.append(f"{path}: {field} must be null or a rate in 0..1")
    # Rates are recomputed from the counts, never trusted: a
    # headline rate that disagrees with its own counts is the
    # easiest way to fake a comparison.
    if all(isinstance(data.get(f), int) and not isinstance(data.get(f), bool)
           for f in COUNT_FIELDS):
        executed = data["selected"] - data["skip"]
        expect = {}
        if suite == "test262":
            expect["pass_rate_executed"] = (
                data["pass"] / executed if executed else None)
            expect["file_pass_rate"] = (
                data["pass"] / data["selected"] if data["selected"] else None)
        else:
            expect["file_pass_rate_executed"] = (
                data["pass"] / executed if executed else None)
            total, passed = data.get("subtests_total"), data.get("subtests_passed")
            for label, value in (("subtests_total", total),
                                 ("subtests_passed", passed)):
                if (not isinstance(value, int) or isinstance(value, bool)
                        or value < 0 or value > 100_000_000):
                    problems.append(
                        f"{path}: {label} must be an integer 0..100000000")
            if (isinstance(total, int) and isinstance(passed, int)
                    and passed > total):
                problems.append(f"{path}: subtests_passed > subtests_total")
            if (isinstance(total, int) and total == 0
                    and isinstance(data.get("pass"), int)
                    and isinstance(data.get("fail"), int)
                    and data["pass"] + data["fail"] > 0):
                problems.append(
                    f"{path}: subtests_total is 0 but files executed")
            if (isinstance(total, int) and total > 0
                    and isinstance(data.get("pass"), int)
                    and isinstance(data.get("fail"), int)
                    and data["pass"] + data["fail"] == 0):
                problems.append(
                    f"{path}: subtests_total > 0 but no file completed")
            if isinstance(total, int) and isinstance(passed, int):
                expect["subtest_pass_rate_completed_files"] = (
                    passed / total if total else None)
        for field, want in expect.items():
            got = data.get(field)
            if want is None:
                if got is not None:
                    problems.append(
                        f"{path}: {field} must be null (zero denominator)")
            elif (not isinstance(got, (int, float)) or isinstance(got, bool)
                    or not 0 <= got <= 1 or abs(got - want) > 1e-9):
                problems.append(
                    f"{path}: {field} {got!r} != recomputed {want!r}")
    return problems


def main(argv):
    if len(argv) > 65:
        print("check-compare-results.py: at most 64 result files",
              file=sys.stderr)
        return 2
    if len(argv) < 3:
        print("usage: check-compare-results.py RESULT.json RESULT.json...",
              file=sys.stderr)
        return 2
    results = []
    problems = []
    for path in argv[1:]:
        if any(ord(c) < 0x20 or ord(c) == 0x7f for c in path):
            # A newline in a path forges extra report lines.
            problems.append(f"result path contains control characters: {path!r}")
            continue
        try:
            data = load(path)
        except (OSError, ValueError, RecursionError) as exc:
            problems.append(str(exc))
            continue
        problems.extend(check_one(path, data))
        results.append((path, data))
    by_suite = {}
    for path, data in results:
        by_suite.setdefault(data.get("suite"), []).append((path, data))
    real_paths = [os.path.realpath(path) for path, _ in results]
    if len(set(real_paths)) != len(real_paths):
        problems.append("same result file given twice")
    inodes = []
    for path, _ in results:
        try:
            info = os.stat(path)
            inodes.append((info.st_dev, info.st_ino))
        except OSError:
            problems.append(f"result file vanished while checking: {path}")
    if len(set(inodes)) != len(inodes):
        problems.append("same result file given twice (hard link)")
    # One binary cannot be two engines in any suite pairing.
    engine_by_binary = {}
    for _path, data in results:
        sha = data.get("binary_sha256")
        engine = data.get("engine")
        if sha in engine_by_binary and engine_by_binary[sha] != engine:
            problems.append(
                f"binary {str(sha)[:12]}... labelled both "
                f"{engine_by_binary[sha]!r} and {engine!r}")
        engine_by_binary.setdefault(sha, engine)
    # One engine, one binary across suites: mixing builds between
    # the test262 and WPT halves makes the pair incomparable.
    identity = {}
    for path, data in results:
        engine = data.get("engine")
        key = (data.get("binary_name"), data.get("binary_version"),
               data.get("binary_sha256"))
        if engine in identity and identity[engine] != key:
            problems.append(
                f"{engine}: binary identity differs across suites")
        identity.setdefault(engine, key)
    for suite, group in by_suite.items():
        if len(group) < 2:
            problems.append(f"{suite}: need at least two engines to compare")
        engines = [d.get("engine") for _, d in group]
        if len(set(engines)) != len(engines):
            problems.append(f"{suite}: duplicate engine in {engines}")
        if "if" not in engines:
            problems.append(f"{suite}: iF result missing; nothing to compare")
        blobs = {json.dumps(d, sort_keys=True) for _, d in group}
        if len(blobs) != len(group):
            problems.append(f"{suite}: identical result contents given twice")
        # One binary cannot be two engines, whatever the labels say.
        by_binary = {}
        for _path, d in group:
            by_binary.setdefault(d.get("binary_sha256"), []).append(d.get("engine"))
        for binary_sha, engines_for_binary in by_binary.items():
            if len(engines_for_binary) > 1:
                problems.append(
                    f"{suite}: engines {sorted(str(e) for e in engines_for_binary)} "
                    f"share binary_sha256 {str(binary_sha)[:12]}...")
        for field in FIXED:
            values = {json.dumps(d.get(field), sort_keys=True)
                      for _, d in group}
            if len(values) > 1:
                problems.append(
                    f"{suite}: {field} differs across engines: "
                    f"{sorted(values)}")
        # Same manifest + sample=0 must discover/select the same
        # denominator; differing counts mean selection differed.
        for field in ("discovered", "selected", "discovery_skipped"):
            values = {d.get(field) for _, d in group}
            if len(values) > 1:
                problems.append(
                    f"{suite}: {field} differs across engines: "
                    f"{sorted(str(v) for v in values)}")
        starts = []
        for _path, d in group:
            text = d.get("started_at")
            if isinstance(text, str):
                try:
                    parsed = datetime.datetime.fromisoformat(
                        text[:-1] + "+00:00" if text.endswith("Z")
                        else text)
                except ValueError:
                    continue
                # A naive stamp is already a check_one problem;
                # mixing it with aware stamps here would crash
                # the spread comparison with TypeError.
                if parsed.tzinfo is not None:
                    starts.append(parsed)
        if len(starts) == len(group) and starts:
            spread = (max(starts) - min(starts)).total_seconds()
            if spread > MAX_STARTED_SPREAD_SECONDS:
                problems.append(
                    f"{suite}: started_at spread {spread:.0f}s exceeds "
                    f"{MAX_STARTED_SPREAD_SECONDS}s")
        loads = [d.get("load_average") for _, d in group]
        # Bound before isfinite: math.isfinite(10**400) raises
        # OverflowError and crashes the gate instead of refusing.
        if all(isinstance(v, (int, float)) and not isinstance(v, bool)
               and 0 <= v <= 1024
               and (not isinstance(v, float) or math.isfinite(v))
               for v in loads) and loads:
            diff = max(loads) - min(loads)
            allowed = max(MAX_LOAD_DIFF_ABSOLUTE,
                          MAX_LOAD_DIFF_RELATIVE * min(loads))
            if diff > allowed:
                problems.append(
                    f"{suite}: load_average spread {diff:.2f} exceeds "
                    f"{allowed:.2f} (loads {sorted(loads)})")
    # The two suite halves are one comparison: manifest, jobs,
    # seed, sample and harness must match across suites too
    # (timeout and test-data commit legitimately differ).
    if len(by_suite) > 1:
        for field in ("manifest_sha256", "jobs", "seed", "sample",
                      "harness"):
            values = {json.dumps(d.get(field), sort_keys=True)
                      for _path, d in results}
            if len(values) > 1:
                problems.append(
                    f"cross-suite: {field} differs between suite "
                    f"halves: {sorted(values)}")
        # The halves are one comparison: a test262 half from one
        # day and a WPT half from another are not same-conditions
        # even when each half is internally within the bound.
        starts = []
        for _path, d in results:
            text = d.get("started_at")
            if isinstance(text, str):
                try:
                    parsed = datetime.datetime.fromisoformat(
                        text[:-1] + "+00:00" if text.endswith("Z")
                        else text)
                except ValueError:
                    continue
                if parsed.tzinfo is not None:
                    starts.append(parsed)
        if len(starts) == len(results) and starts:
            spread = (max(starts) - min(starts)).total_seconds()
            if spread > MAX_STARTED_SPREAD_SECONDS:
                problems.append(
                    f"cross-suite: started_at spread {spread:.0f}s "
                    f"exceeds {MAX_STARTED_SPREAD_SECONDS}s")
        loads = [d.get("load_average") for _path, d in results]
        if all(isinstance(v, (int, float)) and not isinstance(v, bool)
               and 0 <= v <= 1024
               and (not isinstance(v, float) or math.isfinite(v))
               for v in loads) and loads:
            diff = max(loads) - min(loads)
            allowed = max(MAX_LOAD_DIFF_ABSOLUTE,
                          MAX_LOAD_DIFF_RELATIVE * min(loads))
            if diff > allowed:
                problems.append(
                    f"cross-suite: load_average spread {diff:.2f} "
                    f"exceeds {allowed:.2f} (loads {sorted(loads)})")
    if problems:
        for problem in problems:
            print(f"NOT COMPARABLE: {problem}")
        return 1
    for suite, group in sorted(by_suite.items()):
        names = ", ".join(sorted(str(d.get("engine")) for _, d in group))
        print(f"{suite}: comparable across {names} "
              f"(manifest {group[0][1]['manifest_sha256'][:12]}...)")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except BrokenPipeError:
        sys.exit(1)
