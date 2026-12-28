#!/usr/bin/env python3
"""iF 100+100 site runner.

Fixed sites: tests/sites/test-sites.yml (real 100 + function 100 +
function_external 25). The same URLs, one per line, are in
real-sites.txt / function-sites.txt / function-external-sites.txt.
Do not swap URLs: scores are only comparable on the same sites.
Strict judging: a pass requires every check below to hold at once; anything
missing/unverified is a fail (aim: zero false passes).

Usage (from the repository root):
  python3 tests/sites/run_sites.py --check
      # YAML/bin/env sanity only, no site runs
  python3 tests/sites/run_sites.py all --bin ./iFTester --out-dir out
      # real 100 + feature 100, then sheets; ext = external 25,
      # separate from the 200
  python3 tests/sites/run_sites.py real --only 4,6 --bin ./iFTester
      # rerun selected indices, merge into results
  python3 tests/sites/run_sites.py sheets --out-dir out
      # regenerate sheets from existing results (see make_sheet.py)
Run measurements serially, with nothing else heavy running:
parallel load makes the wall times meaningless.
"""
import argparse, json, os, re, resource, signal, subprocess, sys, time

BASE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(BASE))
YAML = os.path.join(BASE, "test-sites.yml")
DEFAULT_BIN = os.path.join(REPO, "iFTester")
DEFAULT_OUT = os.path.join(REPO, "out")
RUN = os.path.join(DEFAULT_OUT, "run100")  # set from --out-dir in main()

WIDTH, HEIGHT = 1024, 700
WALL_MAX_S = 5.0          # strict pass gate (timeout itself is longer)
RSS_MAX_MB = 150.0        # strict pass gate, must hold together with wall
REAL_TIMEOUT_S = 60       # real sites
FUNC_EXT_TIMEOUT_S = 40   # function sites, external (old condition)
FUNC_LOCAL_TIMEOUT_S = 20  # function sites, local file (old condition)
CLICK = "512,350"
CLICK_WAIT_MS = "1500"
RLIMIT_AS = 2560 * 1024 * 1024

# Logging env actually read by the current source (IF_* only; verified by
# grepping getenv-style lookups in iF/ + src/). Old names are never set.
IF_ENV = {
    "IF_TIMING": "1", "IF_MEM_LOG": "1", "IF_GC_LOG": "1",
    "IF_ERROR_STACK": "1", "IF_SCRIPT_LOG": "1", "IF_CSS_STATS": "1",
}

# Block/interstitial vocabulary. Title: full list. Whole log: strong phrases
# only (bare "captcha"/"cloudflare"/"blocked" occur in ordinary page scripts
# and would fail healthy pages; strong phrases still catch interstitials).
BLOCK_TITLE = ["attention required", "just a moment", "403 forbidden",
               "access denied", "robot", "captcha", "are you a robot",
               "verify you are human", "checking your browser",
               "security check", "cloudflare"]
BLOCK_LOG = ["just a moment", "attention required", "verify you are human",
             "are you a robot", "403 forbidden", "checking your browser",
             "enable javascript and cookies to continue"]


def parse_yaml(path=YAML):
    secs, cur, item = {}, None, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^(\w+):\s*$", line)
            if m:
                cur, item = m.group(1), None
                secs[cur] = []
                continue
            m = re.match(r"^\s+- index: (\d+)", line)
            if m and cur:
                item = {"index": int(m.group(1))}
                secs[cur].append(item)
                continue
            m = re.match(r'^\s+(name|url): "(.*)"\s*$', line)
            if m and item is not None:
                item[m.group(1)] = m.group(2)
    return secs


def load_sites(path=YAML):
    secs = parse_yaml(path)
    real = sorted(secs.get("real_sites", []), key=lambda x: x["index"])
    func = sorted(secs.get("function_sites", []), key=lambda x: x["index"])
    ext = sorted(secs.get("function_external_sites", []),
                 key=lambda x: x["index"])
    assert len(real) == 100, f"real_sites={len(real)} != 100"
    assert len(func) == 100, f"function_sites={len(func)} != 100"
    assert len(ext) == 25, f"function_external_sites={len(ext)} != 25"
    for kind, items in (("real", real), ("func", func), ("ext", ext)):
        idx = [it["index"] for it in items]
        assert idx == list(range(len(items))), f"{kind} indices not 0..n-1"
        for it in items:
            assert it.get("name") and it.get("url"), f"{kind} {it} incomplete"
    return real, func, ext


def child_env():
    env = dict(os.environ)
    env.update(IF_ENV)
    return env


def run_logged(args, logpath, timeout):
    """Run one tester process; return (wall, maxrss_mb, exit, timed_out, out).

    maxRSS is this child's own ru_maxrss from os.wait4. RUSAGE_CHILDREN is
    deliberately not used: it is the max over all children waited for so far,
    so one heavy site would poison every later measurement. (/usr/bin/time
    is not installed in this environment.)
    """
    def pre():
        resource.setrlimit(resource.RLIMIT_AS, (RLIMIT_AS, RLIMIT_AS))

    timed = False
    t0 = time.monotonic()
    with open(logpath, "wb") as logf:
        p = subprocess.Popen(args, stdout=logf, stderr=subprocess.STDOUT,
                             preexec_fn=pre, env=child_env(),
                             start_new_session=True)
        deadline = t0 + timeout
        status = rusage = None
        while True:
            pid, status, rusage = os.wait4(p.pid, os.WNOHANG)
            if pid == p.pid:
                break
            if time.monotonic() >= deadline:
                timed = True
                try:
                    os.killpg(p.pid, signal.SIGKILL)
                except (ProcessLookupError, PermissionError):
                    pass
                _, status, rusage = os.wait4(p.pid, 0)
                break
            time.sleep(0.02)
    wall = time.monotonic() - t0
    code = os.waitstatus_to_exitcode(status)
    p.returncode = code  # already reaped via wait4; keep Popen consistent
    rss_mb = rusage.ru_maxrss / 1024.0  # Linux: KiB
    with open(logpath, encoding="utf-8", errors="replace") as f:
        out = f.read()
    with open(logpath, "a", encoding="utf-8") as f:
        f.write(f"\nSAFE wall={wall:.2f}s maxRSS={rss_mb:.1f}MB "
                f"exit={code} timeout={timed}\n")
    return wall, rss_mb, code, timed, out


def _int(pat, out):
    m = re.search(pat, out, re.M)
    return int(m.group(1)) if m else None


def parse(out):
    d = {}
    m = re.search(r"^title: (.*)$", out, re.M)
    d["title"] = m.group(1).strip() if m else None
    d["elements"] = _int(r"^elements: (\d+)", out)
    d["draw"] = _int(r"^draw items: (\d+)", out)
    d["errors"] = _int(r"scripts run: \d+ \([^)]*\), errors: (\d+)", out)
    d["scripts"] = _int(r"^scripts run: (\d+)", out)
    d["status"] = _int(r"^status: (\d+)", out)
    d["images"] = _int(r"^images: (\d+)", out)
    m = re.search(r"images fetched: (\d+), failed: (\d+)", out)
    d["img_ok"] = int(m.group(1)) if m else None
    d["img_fail"] = int(m.group(2)) if m else None
    m = re.search(r"external css: (\d+) fetched \((\d+) bytes\), "
                  r"(\d+) failed(?:, (\d+) skipped)?", out)
    d["css_ok"] = int(m.group(1)) if m else None
    d["css_fail"] = int(m.group(3)) if m else None
    d["css_skip"] = int(m.group(4)) if m and m.group(4) else None
    m = re.search(r"external scripts: (\d+) fetched \((\d+) bytes\), "
                  r"(\d+) failed, (\d+) skipped", out)
    d["js_ok"] = int(m.group(1)) if m else None
    d["js_fail"] = int(m.group(3)) if m else None
    d["js_skip"] = int(m.group(4)) if m else None
    m = re.search(r"^(click-(?:hit|miss).*)$", out, re.M)
    d["click"] = m.group(1) if m else None
    d["fault"] = bool(re.search(r"\[fault\]|panic:|abort\(", out))
    low = out.lower()
    d["blocked_log"] = [p for p in BLOCK_LOG if p in low]
    d["timing"] = [l for l in out.splitlines() if l.startswith("timing ")]
    d["err_lines"] = [l[:200] for l in out.splitlines()
                      if re.search(r"error|Error|exception|Cannot|failed|"
                                   r"budget|limit|abort|panic", l)][:8]
    return d


def ppm_info(ppm):
    """(nonwhite_pct, width, height) or (None, None, None) if unreadable."""
    try:
        from PIL import Image
        with Image.open(ppm) as im:
            w, h = im.size
            small = im.convert("RGB").resize((256, 175))
            px = list(small.getdata())
        nw = sum(1 for r, g, b in px if r < 245 or g < 245 or b < 245)
        return round(100 * nw / len(px), 2), w, h
    except Exception:
        return None, None, None


def judge_strict(r, click_expected):
    """Real / external-function / external sites. Every gate must hold."""
    reasons = []
    if r["timeout"]:
        reasons.append("timeout")
    if r["exit"] != 0:
        reasons.append(f"exit={r['exit']}")
    if r.get("fault"):
        reasons.append("fault/panic in log")
    if r["wall"] > WALL_MAX_S:
        reasons.append(f"wall={r['wall']:.2f}s>{WALL_MAX_S}s")
    if r.get("rss_mb") is None:
        reasons.append("maxRSS未計測")
    elif r["rss_mb"] > RSS_MAX_MB:
        reasons.append(f"maxRSS={r['rss_mb']:.1f}MB>{RSS_MAX_MB}MB")
    if not r.get("title"):
        reasons.append("titleなし")
    else:
        hit = [p for p in BLOCK_TITLE if p in r["title"].lower()]
        if hit:
            reasons.append(f"遮断語彙title={hit} title={r['title'][:60]}")
    if r.get("blocked_log"):
        reasons.append(f"遮断語彙log={r['blocked_log']}")
    if r.get("elements") is None:
        reasons.append("elements行なし")
    elif r["elements"] < 200:
        reasons.append(f"elements={r['elements']}<200")
    if r.get("draw") is None:
        reasons.append("draw行なし")
    elif r["draw"] < 200:
        reasons.append(f"draw={r['draw']}<200")
    if r.get("ppm_w") is None:
        reasons.append("ppmなし/読めない")
    elif (r["ppm_w"], r["ppm_h"]) != (WIDTH, HEIGHT):
        reasons.append(f"ppm寸法={r['ppm_w']}x{r['ppm_h']}!={WIDTH}x{HEIGHT}")
    if r.get("nonwhite") is None:
        reasons.append("非白率未計測")
    elif r["nonwhite"] < 1.0:
        reasons.append(f"非白={r['nonwhite']}%<1%")
    if r.get("errors") is None:
        reasons.append("errors行なし")
    elif r["errors"] != 0:
        reasons.append(f"errors={r['errors']}")
    for key, label in (("img_fail", "画像取得失敗"), ("css_fail", "CSS取得失敗"),
                       ("js_fail", "JS取得失敗")):
        if r.get(key) is None:
            reasons.append(f"{label}行なし(未確認)")
        elif r[key] > 0:
            reasons.append(f"{label}{r[key]}")
    if r.get("status") is None:
        reasons.append("status行なし")
    elif r["status"] >= 400:
        reasons.append(f"HTTP status={r['status']}")
    elif r["status"] < 200:
        reasons.append(f"HTTP status={r['status']}<200")
    if click_expected and not r.get("click"):
        reasons.append("click行なし(操作未確認)")
    return not reasons, reasons


def judge_func_local(r, out):
    """Local function sites: old FUNCRESULT condition, plus the strict
    wall/maxRSS simultaneous gate and fault check."""
    reasons = []
    if r["timeout"]:
        reasons.append("timeout")
    if r["exit"] != 0:
        reasons.append(f"exit={r['exit']}")
    if r.get("fault"):
        reasons.append("fault/panic in log")
    if r["wall"] > WALL_MAX_S:
        reasons.append(f"wall={r['wall']:.2f}s>{WALL_MAX_S}s")
    if r.get("rss_mb") is None:
        reasons.append("maxRSS未計測")
    elif r["rss_mb"] > RSS_MAX_MB:
        reasons.append(f"maxRSS={r['rss_mb']:.1f}MB>{RSS_MAX_MB}MB")
    if r.get("errors") is None:
        reasons.append("errors行なし")
    elif r["errors"] != 0:
        reasons.append(f"errors={r['errors']}")
    if r.get("ppm_w") is None:
        reasons.append("ppmなし/読めない")
    m = re.search(r"FUNCRESULT \S+ PASS=(\d+) FAIL=(\d+) NOTES=(.*)", out)
    if not m:
        reasons.append("FUNCRESULTなし(スクリプト未完/クラッシュ)")
        r["pass_n"] = r["fail_n"] = None
        r["notes"] = None
    else:
        r["pass_n"], r["fail_n"], r["notes"] = (
            int(m.group(1)), int(m.group(2)), m.group(3))
        if r["fail_n"] != 0:
            reasons.append(f"FAIL={r['fail_n']} [{r['notes']}]")
        if r["pass_n"] == 0:
            reasons.append("PASS=0")
    return not reasons, reasons


def do(binpath, kind, idx, name, target, timeout, click):
    slug = f"{kind}{idx:03d}"
    ppm = os.path.join(RUN, "shots", slug + ".ppm")
    log = os.path.join(RUN, "logs", slug + ".log")
    args = [binpath, "render"]
    args += ["--url", target] if target.startswith("http") else [target]
    args += ["--out", ppm, "--width", str(WIDTH), "--height", str(HEIGHT),
             "--desktop", "--run-scripts"]
    if click:
        args += ["--click", CLICK, "--click-wait-ms", CLICK_WAIT_MS]
    wall, rss, code, timed, out = run_logged(args, log, timeout)
    r = {"kind": kind, "idx": idx, "name": name, "url": target,
         "wall": round(wall, 2), "rss_mb": round(rss, 1),
         "exit": code, "timeout": timed, "ppm": ppm, "log": log,
         "bin": binpath}
    r.update(parse(out))
    r["nonwhite"], r["ppm_w"], r["ppm_h"] = (
        ppm_info(ppm) if os.path.exists(ppm) else (None, None, None))
    if kind == "func" and not target.startswith("http"):
        r["ok"], r["reasons"] = judge_func_local(r, out)
    else:
        r["ok"], r["reasons"] = judge_strict(r, click_expected=click)
    print(f"{slug} {'PASS' if r['ok'] else 'FAIL'} {name} wall={r['wall']}s "
          f"rss={r['rss_mb']}MB draw={r.get('draw')} err={r.get('errors')} "
          f"nw={r.get('nonwhite')} {';'.join(r['reasons'][:3])}", flush=True)
    return r


def plan(kind, items):
    """(timeout, click) per old conditions."""
    out = []
    for it in items:
        ext = it["url"].startswith("http")
        if kind == "real":
            out.append((it, REAL_TIMEOUT_S, True))
        elif kind == "ext":
            out.append((it, FUNC_EXT_TIMEOUT_S, True))
        else:  # func: external 40s+click, local 20s no click (old)
            out.append((it, FUNC_EXT_TIMEOUT_S if ext
                        else FUNC_LOCAL_TIMEOUT_S, ext))
    return out


def run_kind(binpath, kind, items, only=None):
    os.makedirs(os.path.join(RUN, "logs"), exist_ok=True)
    os.makedirs(os.path.join(RUN, "shots"), exist_ok=True)
    path = os.path.join(RUN, f"results-{kind}.json")
    prev = {}
    if only and os.path.exists(path):
        prev = {r["idx"]: r for r in json.load(open(path, encoding="utf-8"))}
    res = dict(prev)
    for it, timeout, click in plan(kind, items):
        if only and it["index"] not in only:
            continue
        res[it["index"]] = do(binpath, kind, it["index"], it["name"],
                              it["url"], timeout, click)
        ordered = [res[k] for k in sorted(res)]
        with open(path, "w", encoding="utf-8") as f:
            json.dump(ordered, f, ensure_ascii=False, indent=1)
    ordered = [res[k] for k in sorted(res)]
    ok = sum(1 for r in ordered if r.get("ok"))
    print(f"{kind.upper()} TOTAL 合格{ok}/{len(ordered)} "
          f"不合格{len(ordered) - ok} (対象{len(items)})", flush=True)
    return ordered


def make_sheets():
    sys.path.insert(0, BASE)
    from make_sheet import sheets_from_dir
    return sheets_from_dir(os.path.dirname(RUN))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", nargs="?", default="all",
                    choices=["all", "real", "func", "ext", "sheets"])
    ap.add_argument("--check", action="store_true",
                    help="YAML/bin/env sanity only; runs no sites")
    ap.add_argument("--bin", default=os.environ.get("IF_TESTER_BIN",
                                                    DEFAULT_BIN))
    ap.add_argument("--only", default="",
                    help="comma-separated indices to rerun (merge results)")
    ap.add_argument("--yaml", default=YAML, help="fixed site list")
    ap.add_argument("--out-dir", default=DEFAULT_OUT,
                    help="results/logs/shots/sheets go here")
    a = ap.parse_args(argv)
    global RUN
    RUN = os.path.join(os.path.abspath(a.out_dir), "run100")
    real, func, ext = load_sites(a.yaml)
    print(f"YAML real={len(real)} func={len(func)} ext={len(ext)} "
          f"bin={a.bin}", flush=True)
    if a.check:
        print(f"bin exists={os.path.exists(a.bin)} "
              f"executable={os.access(a.bin, os.X_OK)}", flush=True)
        print(f"env={IF_ENV}", flush=True)
        print(f"real timeout={REAL_TIMEOUT_S}s func-ext="
              f"{FUNC_EXT_TIMEOUT_S}s func-local={FUNC_LOCAL_TIMEOUT_S}s "
              f"gate wall<={WALL_MAX_S}s rss<={RSS_MAX_MB}MB "
              f"{WIDTH}x{HEIGHT} desktop run-scripts click={CLICK}",
              flush=True)
        return 0
    if a.mode == "sheets":
        make_sheets()
        return 0
    if not os.access(a.bin, os.X_OK):
        print(f"ERROR bin not executable: {a.bin}", file=sys.stderr)
        return 2
    only = ({int(x) for x in a.only.split(",") if x.strip()}
            if a.only else None)
    kinds = {"all": [("real", real), ("func", func)],
             "real": [("real", real)], "func": [("func", func)],
             "ext": [("ext", ext)]}[a.mode]
    for kind, items in kinds:
        run_kind(a.bin, kind, items, only=only)
    make_sheets()
    return 0


if __name__ == "__main__":
    sys.exit(main())
