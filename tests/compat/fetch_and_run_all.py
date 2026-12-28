#!/usr/bin/env python3
"""Fetch test262/WPT (pinned sparse subsets) and run all of them.

The fetched data is a sparse subset of each suite, not the whole
suite; results must say so. "All" here means every discovered
test in the fetched subset (run_compat.py --sample 0), with the
same conditions as the recorded measurements: seed 20261222,
jobs 1, test262 timeout 5s variants both, WPT timeout 8s
--wpt-harness real, --require-preflight.

Usage (from the repository root):
  python3 tests/compat/fetch_and_run_all.py --bin ./iFTester
      # fetch into compat-data/, then run both suites in full.
      # This takes a long time; run it serially with nothing
      # else heavy running, or wall/timeout counts are polluted.
  python3 tests/compat/fetch_and_run_all.py --fetch-only
  python3 tests/compat/fetch_and_run_all.py --check
      # verify fetched trees are at the pinned commits; run nothing
  python3 tests/compat/fetch_and_run_all.py --bin ./iFTester --sample 3
      # smoke check only; a sampled run is not a score
Options: --suite both|test262|wpt, --data-dir DIR (default
compat-data), --out-dir DIR (default compat-data/results),
--jobs N (default 1; measurements use 1).
"""
import argparse
import os
import subprocess
import sys

BASE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(BASE))
RUNNER = os.path.join(BASE, "run_compat.py")
SEED = "20261222"

SUITES = {
    "test262": {
        "url": "https://github.com/tc39/test262.git",
        "commit": "3bdf15a6e251c469fea90cc613486b84272785a7",
        "sparse": [
            "harness",
            "test/built-ins/Array", "test/built-ins/Boolean",
            "test/built-ins/Date", "test/built-ins/Error",
            "test/built-ins/Function", "test/built-ins/JSON",
            "test/built-ins/Map", "test/built-ins/Math",
            "test/built-ins/Number", "test/built-ins/Object",
            "test/built-ins/Promise", "test/built-ins/RegExp",
            "test/built-ins/Set", "test/built-ins/String",
            "test/built-ins/Symbol", "test/built-ins/global",
            "test/built-ins/parseFloat", "test/built-ins/parseInt",
            "test/language/expressions", "test/language/statements",
            "test/language/types",
        ],
        "probe": os.path.join("harness", "sta.js"),
        "args": ["--timeout", "5", "--variants", "both"],
    },
    "wpt": {
        "url": "https://github.com/web-platform-tests/wpt.git",
        "commit": "595659f65b9732f71096e7552e8a48ede484eab6",
        "sparse": [
            "css/css-syntax", "css/cssom", "dom/events", "dom/nodes",
            "dom/traversal", "fetch/api/headers", "html/dom",
            "resources", "url",
        ],
        "probe": os.path.join("resources", "testharness.js"),
        "args": ["--timeout", "8", "--wpt-harness", "real"],
    },
}


def run(cmd, **kw):
    print("+", " ".join(cmd), flush=True)
    return subprocess.run(cmd, **kw).returncode


def git_head(path):
    r = subprocess.run(["git", "-C", path, "rev-parse", "HEAD"],
                       capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def fetch(name, data_dir):
    """Clone the pinned sparse subset, or verify an existing tree."""
    spec = SUITES[name]
    dest = os.path.join(data_dir, name)
    if os.path.isdir(dest):
        head = git_head(dest)
        if head != spec["commit"]:
            print(f"{name}: existing tree at {head or 'unknown'}, "
                  f"pinned is {spec['commit']}; refusing to use it. "
                  f"Move it aside and re-run to fetch fresh.",
                  file=sys.stderr)
            return False
        if not os.path.isfile(os.path.join(dest, spec["probe"])):
            print(f"{name}: {spec['probe']} missing under {dest}",
                  file=sys.stderr)
            return False
        print(f"{name}: already fetched at pinned commit "
              f"{spec['commit'][:12]} ({dest})", flush=True)
        return True
    os.makedirs(data_dir, exist_ok=True)
    # Fetch only the pinned commit (depth 1, blob-filtered) and
    # only the sparse paths: a plain clone pulls the whole
    # history/tree and can take very long on a slow link.
    steps = [
        ["git", "init", dest],
        ["git", "-C", dest, "remote", "add", "origin", spec["url"]],
        ["git", "-C", dest, "sparse-checkout", "init", "--cone"],
        ["git", "-C", dest, "sparse-checkout", "set"] + spec["sparse"],
        ["git", "-C", dest, "fetch", "--filter=blob:none",
         "--depth", "1", "origin", spec["commit"]],
        ["git", "-C", dest, "checkout", "FETCH_HEAD"],
    ]
    for cmd in steps:
        if run(cmd) != 0:
            print(f"{name}: fetch step failed: {' '.join(cmd)}",
                  file=sys.stderr)
            return False
    head = git_head(dest)
    if head != spec["commit"] or not os.path.isfile(
            os.path.join(dest, spec["probe"])):
        print(f"{name}: fetched tree does not verify "
              f"(HEAD={head}, probe={spec['probe']})", file=sys.stderr)
        return False
    print(f"{name}: fetched pinned sparse subset {spec['commit'][:12]} "
          f"into {dest}", flush=True)
    return True


def check(name, data_dir):
    spec = SUITES[name]
    dest = os.path.join(data_dir, name)
    head = git_head(dest) if os.path.isdir(dest) else ""
    ok = head == spec["commit"] and os.path.isfile(
        os.path.join(dest, spec["probe"]))
    print(f"{name}: {'ok' if ok else 'NOT READY'} head={head or '-'} "
          f"pinned={spec['commit']} dir={dest}", flush=True)
    return ok


def run_suite(name, data_dir, out_dir, binpath, sample, jobs):
    spec = SUITES[name]
    os.makedirs(out_dir, exist_ok=True)
    tmpdir = os.path.join(out_dir, "tmp")
    os.makedirs(tmpdir, exist_ok=True)
    out = os.path.join(out_dir, f"{name}-all.json" if sample == 0
                       else f"{name}-sample{sample}.json")
    cmd = [sys.executable, RUNNER, name,
           "--root", os.path.join(data_dir, name),
           "--bin", binpath,
           "--tmpdir", tmpdir,
           "--sample", str(sample), "--seed", SEED,
           "--jobs", str(jobs),
           "--require-preflight",
           "--out", out] + spec["args"]
    if os.path.isfile(out + ".partial.jsonl"):
        cmd.append("--resume")
    print(f"{name}: running {'ALL discovered tests' if sample == 0 else f'sample {sample} (smoke only, not a score)'}"
          f" -> {out}", flush=True)
    return run(cmd)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--bin", default=os.environ.get(
        "IF_TESTER_BIN", os.path.join(REPO, "iFTester")))
    ap.add_argument("--suite", choices=["both", "test262", "wpt"],
                    default="both")
    ap.add_argument("--data-dir", default=os.path.join(REPO, "compat-data"))
    ap.add_argument("--out-dir", default="")
    ap.add_argument("--sample", type=int, default=0,
                    help="0 = all discovered tests (default); "
                         ">0 is a smoke check, not a score")
    ap.add_argument("--jobs", type=int, default=1)
    ap.add_argument("--fetch-only", action="store_true")
    ap.add_argument("--check", action="store_true",
                    help="verify pinned trees only; fetch/run nothing")
    a = ap.parse_args(argv)
    names = ["wpt", "test262"] if a.suite == "both" else [a.suite]
    data_dir = os.path.abspath(a.data_dir)
    out_dir = os.path.abspath(a.out_dir) if a.out_dir else os.path.join(
        data_dir, "results")
    if a.check:
        return 0 if all(check(n, data_dir) for n in names) else 2
    for n in names:
        if not fetch(n, data_dir):
            return 2
    if a.fetch_only:
        print("fetch done; nothing run", flush=True)
        return 0
    if not os.access(a.bin, os.X_OK):
        print(f"ERROR bin not executable: {a.bin}", file=sys.stderr)
        return 2
    rc = 0
    for n in names:
        rc = run_suite(n, data_dir, out_dir, a.bin, a.sample,
                       a.jobs) or rc
    print("done. Fetched data is a sparse subset, not the whole "
          "test262/WPT suites; report it that way.", flush=True)
    return rc


if __name__ == "__main__":
    sys.exit(main())
