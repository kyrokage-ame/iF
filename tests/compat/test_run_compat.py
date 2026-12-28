#!/usr/bin/env python3
"""Unit tests for run_compat.py using a fake engine binary.

Run: python3 -m unittest tests.compat.test_run_compat  (from repo root)
 or: python3 tests/compat/test_run_compat.py
No real test262/WPT data or Illca binary is needed.
"""
import os
import pathlib
import re
import stat
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run_compat as rc

PRELUDE = "mobile prelude error: SyntaxError: expected ')' at line 1\n"

FAKE = r'''#!/usr/bin/env python3
import os, re, sys
mode = os.environ.get("FAKE_MODE", "")
PRELUDE = "" if os.environ.get("FAKE_NO_PRELUDE") else "mobile prelude error: SyntaxError: expected ')' at line 1\n"
if sys.argv[1] == "run-js":
    sys.stderr.write(PRELUDE)
    src = open(sys.argv[2], encoding="utf-8").read()
    if "compat-preflight-ok" in src:
        print("compat-preflight-ok"); sys.exit(0)
    if "compat-preflight" in src:
        sys.stderr.write("error: TypeError: compat-preflight\n"); sys.exit(1)
    if mode == "throw-type":
        sys.stderr.write("error: TypeError: boom\n"); sys.exit(1)
    if mode == "throw-syntax":
        sys.stderr.write("error: SyntaxError: bad\n"); sys.exit(1)
    if mode == "silent-fail":
        sys.exit(1)
    if mode == "print-type":
        print("TypeError"); sys.exit(0)
    if mode == "exit-zero-error":
        sys.stderr.write("error: TypeError: boom\n"); sys.exit(0)
    if mode == "async-forged":
        print("prefix Test262:AsyncTestComplete suffix"); sys.exit(0)
    if mode == "async-complete":
        print("Test262:AsyncTestComplete"); sys.exit(0)
    if mode == "huge":
        for i in range(30000):
            print("x" * 100)
        print("Test262:AsyncTestComplete"); sys.exit(0)
    print("ok"); sys.exit(0)
if sys.argv[1] == "render":
    page = open(sys.argv[2], encoding="utf-8").read()
    m = re.search(r'__wptNonce = "([0-9a-f]+)"', page)
    nonce = m.group(1) if m else "none"
    sys.stderr.write(PRELUDE)
    if "preflight-async" in page:
        print("WPTTEST\t%s\tPASS\tpreflight-sync" % nonce)
        print("WPTTEST\t%s\tPASS\tpreflight-async" % nonce)
        print("WPTHARNESS\t%s\t0\t" % nonce)
        print("WPTSUMMARY\t%s\t2\t0" % nonce)
    elif mode == "wpt-pass":
        print("WPTTEST\t%s\tPASS\ta" % nonce)
        print("WPTHARNESS\t%s\t0\t" % nonce)
        print("WPTSUMMARY\t%s\t1\t0" % nonce)
    elif mode == "wpt-forged":
        # Marker text without the nonce must not count.
        print("WPTTEST\tPASS\tforged")
        print("WPTSUMMARY\t1\t0")
    elif mode == "wpt-mismatch":
        print("WPTTEST\t%s\tPASS\ta" % nonce)
        print("WPTHARNESS\t%s\t0\t" % nonce)
        print("WPTSUMMARY\t%s\t2\t0" % nonce)
    elif mode == "wpt-duplicate-summary":
        print("WPTTEST\t%s\tPASS\ta" % nonce)
        print("WPTHARNESS\t%s\t0\t" % nonce)
        print("WPTSUMMARY\t%s\t1\t0" % nonce)
        print("WPTSUMMARY\t%s\t1\t0" % nonce)
    elif mode == "wpt-no-harness-line":
        print("WPTTEST\t%s\tPASS\ta" % nonce)
        print("WPTSUMMARY\t%s\t1\t0" % nonce)
    elif mode == "wpt-cannot-write":
        print("WPTTEST\t%s\tPASS\ta" % nonce)
        print("WPTHARNESS\t%s\t0\t" % nonce)
        print("WPTSUMMARY\t%s\t1\t0" % nonce)
        sys.stderr.write("error: cannot write out.ppm\n"); sys.exit(1)
    sys.exit(0)
sys.exit(2)
'''


class FakeEngineCase(unittest.TestCase):
    def setUp(self):
        self.td = tempfile.TemporaryDirectory()
        self.addCleanup(self.td.cleanup)
        self.bin = os.path.join(self.td.name, "fake-illca")
        with open(self.bin, "w") as f:
            f.write(FAKE)
        os.chmod(self.bin, os.stat(self.bin).st_mode | stat.S_IEXEC)

    def set_mode(self, mode):
        os.environ["FAKE_MODE"] = mode
        self.addCleanup(os.environ.pop, "FAKE_MODE", None)


class TestPreludeStripping(unittest.TestCase):
    def test_strips_all_prelude_names_and_keeps_rest(self):
        text = PRELUDE + "xhr prelude error: ReferenceError: x\nerror: TypeError: real\n"
        clean, prelude = rc.strip_prelude_errors(text)
        self.assertEqual(clean, "error: TypeError: real")
        self.assertEqual(len(prelude), 2)

    def test_classify_ignores_prelude_syntax_error(self):
        clean, _ = rc.strip_prelude_errors(PRELUDE + "error: TypeError: boom\n")
        self.assertEqual(rc.classify_error(clean), "type")

    def test_classify_plain_error_and_test262_error(self):
        self.assertEqual(rc.classify_error("error: Error: assertion"), "assertion-or-generic-error")
        self.assertEqual(rc.classify_error("error: Test262Error: x"), "assertion")
        self.assertEqual(rc.thrown_error_name("error: SyntaxError: x"), "SyntaxError")

    def test_classify_silent_and_unclassified(self):
        self.assertEqual(rc.classify_error(""), "silent-error")
        self.assertEqual(rc.classify_error("something else"), "unclassified-error")


class TestTest262(FakeEngineCase):
    def make_root(self, test_src):
        root = os.path.join(self.td.name, "t262")
        os.makedirs(os.path.join(root, "harness"))
        os.makedirs(os.path.join(root, "test", "language"))
        for name in ("sta.js", "assert.js"):
            pathlib.Path(root,"harness",name).write_text("")
        path = os.path.join(root, "test", "language", "t.js")
        with open(path, "w") as f:
            f.write(test_src)
        item = {"path": path, "rel": "test/language/t.js", "category": "language"}
        return root, item

    def run_one(self, test_src, mode):
        root, item = self.make_root(test_src)
        self.set_mode(mode)
        return rc.run_test262_one((item, self.bin, root, 5, "sloppy", self.td.name))[0]

    def test_negative_syntax_not_passed_by_prelude_line(self):
        src = "/*---\nnegative:\n  phase: parse\n  type: SyntaxError\n---*/\nvar x = ;\n"
        r = self.run_one(src, "silent-fail")
        self.assertEqual(r["status"], "fail")
        self.assertEqual(r["reason"], "negative-unclassified-error")
        self.assertEqual(r["prelude_error_count"], 1)

    def test_negative_syntax_passes_on_real_throw(self):
        src = "/*---\nnegative:\n  phase: parse\n  type: SyntaxError\n---*/\nvar x = ;\n"
        r = self.run_one(src, "throw-syntax")
        self.assertEqual(r["status"], "pass")
        self.assertEqual(r["prelude_error_count"], 1)

    def test_failure_classified_by_thrown_type_not_prelude(self):
        r = self.run_one("throw new TypeError();\n", "throw-type")
        self.assertEqual((r["status"], r["reason"]), ("fail", "type"))
        self.assertEqual(r["detail"], "error: TypeError: boom")

    def test_printed_error_name_is_not_a_throw(self):
        src = "/*---\nnegative:\n  phase: runtime\n  type: TypeError\n---*/\nprint('TypeError');\n"
        r = self.run_one(src, "print-type")
        self.assertEqual((r["status"], r["reason"]), ("fail", "negative-not-thrown"))


class TestWpt(FakeEngineCase):
    def run_one(self, mode, harness="shim"):
        root = os.path.join(self.td.name, "wpt")
        os.makedirs(os.path.join(root, "resources"), exist_ok=True)
        os.makedirs(os.path.join(root, "dom"), exist_ok=True)
        pathlib.Path(root,"resources","testharness.js").write_text("")
        path = os.path.join(root, "dom", "t.html")
        with open(path, "w") as f:
            f.write('<script src="/resources/testharness.js"></script>'
                    '<script>test(function(){}, "a");</script>')
        item = {"path": path, "rel": "dom/t.html", "category": "dom"}
        self.set_mode(mode)
        return rc.run_wpt_one((item, self.bin, root, 5, harness, self.td.name))

    def test_pass_records_prelude_but_detail_is_clean(self):
        r = self.run_one("wpt-pass")
        self.assertEqual(r["status"], "pass")
        self.assertEqual(r["prelude_error_count"], 1)
        self.assertNotIn("prelude", r["detail"])

    def test_forged_markers_without_nonce_do_not_count(self):
        r = self.run_one("wpt-forged")
        self.assertEqual((r["status"], r["reason"]), ("fail", "no-results"))
        self.assertEqual(r["sub_pass"], 0)

    def test_summary_mismatch_fails(self):
        r = self.run_one("wpt-mismatch")
        self.assertEqual((r["status"], r["reason"]), ("fail", "summary-mismatch"))

    def test_duplicate_summary_fails(self):
        r = self.run_one("wpt-duplicate-summary")
        self.assertEqual((r["status"], r["reason"]), ("fail", "summary-mismatch"))

    def test_missing_harness_line_fails(self):
        r = self.run_one("wpt-no-harness-line")
        self.assertEqual((r["status"], r["reason"]), ("fail", "harness-status-missing"))

    def test_cannot_write_is_infra_error_not_fail(self):
        r = self.run_one("wpt-cannot-write")
        self.assertEqual((r["status"], r["reason"]), ("error", "infra-render-output"))

    def test_discovery_counts_unrun_forms_and_skips_by_name(self):
        root = os.path.join(self.td.name, "wpt2")
        os.makedirs(os.path.join(root, "dom"))
        for name in ("a.html", "b.tentative.html", "c.https.html", "d.h2.html",
                     "e.any.js", "f.window.js", "g.worker.js", "h.xhtml",
                     "i-manual.html", "j.sub.html"):
            pathlib.Path(root,"dom",name).write_text("")
        items, skipped = rc.discover_wpt(root)
        self.assertEqual([it["rel"] for it in items], ["dom/a.html"])
        self.assertEqual(skipped["tentative"], 1)
        self.assertEqual(skipped["https-required"], 1)
        self.assertEqual(skipped["h2-required"], 1)
        self.assertEqual(skipped["any-js-not-run"], 1)
        self.assertEqual(skipped["window-js-not-run"], 1)
        self.assertEqual(skipped["worker-js-not-run"], 1)
        self.assertEqual(skipped["xhtml-not-run"], 1)
        self.assertEqual(skipped["manual"], 1)
        self.assertEqual(skipped["substitution"], 1)


class TestSummarize(unittest.TestCase):
    def test_completed_vs_partial_subtests_and_pass_clean(self):
        results = [
            {"rel": "a", "category": "dom", "status": "pass", "reason": "",
             "sub_pass": 3, "sub_fail": 1, "summary_present": True, "exit_code": 0,
             "prelude_error_count": 1, "prelude_errors": ["mobile prelude error: x"]},
            {"rel": "b", "category": "dom", "status": "fail", "reason": "timeout",
             "sub_pass": 10, "sub_fail": 0, "summary_present": False, "exit_code": None,
             "prelude_error_count": 0, "prelude_errors": []},
        ]
        s = rc.summarize("wpt", 2, {}, 2, results)
        self.assertEqual(s["subtest_pass_rate_completed_files"], 75.0)
        self.assertEqual(s["subtests_pass_partial_files"], 10)
        self.assertEqual(s["pass_clean"], 0)
        self.assertEqual(s["pass_with_prelude_error"], 1)
        self.assertEqual(s["records_with_prelude_error"], 1)


class TestStrictness(FakeEngineCase):
    def make_root(self, test_src, harness=True):
        root = os.path.join(self.td.name, "t262")
        os.makedirs(os.path.join(root, "harness"), exist_ok=True)
        os.makedirs(os.path.join(root, "test", "language"), exist_ok=True)
        if harness:
            for name in ("sta.js", "assert.js", "doneprintHandle.js"):
                pathlib.Path(root, "harness", name).write_text("")
        path = os.path.join(root, "test", "language", "t.js")
        pathlib.Path(path).write_text(test_src)
        return root, {"path": path, "rel": "test/language/t.js",
                      "category": "language"}

    def run_one(self, test_src, mode, harness=True):
        root, item = self.make_root(test_src, harness)
        self.set_mode(mode)
        return rc.run_test262_one((item, self.bin, root, 5, "sloppy",
                                   self.td.name))[0]

    def test_missing_harness_is_error_not_vacuous_pass(self):
        r = self.run_one("1;\n", "ok", harness=False)
        self.assertEqual((r["status"], r["reason"]),
                         ("error", "missing-harness:sta.js"))

    def test_exit_zero_with_error_line_is_not_pass(self):
        r = self.run_one("1;\n", "exit-zero-error")
        self.assertEqual((r["status"], r["reason"]),
                         ("fail", "exit-zero-with-error-line"))

    def test_async_marker_must_be_own_line(self):
        src = "/*---\nflags: [async]\n---*/\n"
        r = self.run_one(src, "async-forged")
        self.assertEqual((r["status"], r["reason"]), ("fail", "async-incomplete"))
        r = self.run_one(src, "async-complete")
        self.assertEqual(r["status"], "pass")

    def test_huge_output_capped_but_tail_marker_kept(self):
        src = "/*---\nflags: [async]\n---*/\n"
        r = self.run_one(src, "huge")
        self.assertEqual(r["status"], "pass")
        self.assertTrue(r["output_truncated"])

    def test_discovery_counts_non_js_and_fixture(self):
        root = os.path.join(self.td.name, "t262d")
        os.makedirs(os.path.join(root, "test", "language"))
        for name in ("a.js", "b_FIXTURE.js", "c_FIXTURE.json", "djs"):
            pathlib.Path(root, "test", "language", name).write_text("")
        items, skipped = rc.discover_test262(root)
        self.assertEqual([it["rel"] for it in items], ["test/language/a.js"])
        self.assertEqual(skipped["fixture"], 2)
        self.assertEqual(skipped["non-js-file"], 1)

    def test_wpt_discovery_counts_svg_xml_tests_not_fixtures(self):
        root = os.path.join(self.td.name, "wpt3")
        os.makedirs(os.path.join(root, "dom"))
        pathlib.Path(root, "dom", "a.svg").write_text(
            '<script src="/resources/testharness.js"></script>')
        pathlib.Path(root, "dom", "b.svg").write_text("<svg/>")
        pathlib.Path(root, "dom", "c.xml").write_text(
            '<script src="/resources/testharness.js"></script>')
        items, skipped = rc.discover_wpt(root)
        self.assertEqual(items, [])
        self.assertEqual(skipped["svg-not-run"], 1)
        self.assertEqual(skipped["xml-not-run"], 1)

    def test_sample_reaches_requested_size_when_group_capped(self):
        items = ([{"rel": "a/%d" % i, "category": "a"} for i in range(2)]
                 + [{"rel": "b/%d" % i, "category": "b"} for i in range(98)])
        chosen = rc.stratified_sample(items, 99, 1)
        self.assertEqual(len(chosen), 99)


class TestPreflightAndMain(FakeEngineCase):
    def make_wpt_root(self):
        root = os.path.join(self.td.name, "wpt")
        os.makedirs(os.path.join(root, "resources"), exist_ok=True)
        os.makedirs(os.path.join(root, "dom"), exist_ok=True)
        pathlib.Path(root, "resources", "testharness.js").write_text("")
        pathlib.Path(root, "dom", "t.html").write_text(
            '<script src="/resources/testharness.js"></script>'
            '<script>test(function(){}, "a");</script>')
        return root

    def test_preflight_fails_with_prelude_error(self):
        root = self.make_wpt_root()
        pf = rc.run_preflight("wpt", self.bin, root, "shim", self.td.name)
        self.assertFalse(pf["ok"])
        self.assertTrue(all(not p["ok"] for p in pf["probes"]))

    def test_preflight_passes_clean(self):
        root = self.make_wpt_root()
        os.environ["FAKE_NO_PRELUDE"] = "1"
        self.addCleanup(os.environ.pop, "FAKE_NO_PRELUDE", None)
        pf = rc.run_preflight("wpt", self.bin, root, "shim", self.td.name)
        self.assertTrue(pf["ok"], pf)

    def test_require_preflight_aborts_without_writing_out(self):
        root = self.make_wpt_root()
        out = os.path.join(self.td.name, "result.json")
        code = rc.main(["wpt", "--root", root, "--bin", self.bin,
                        "--tmpdir", self.td.name, "--out", out,
                        "--require-preflight"])
        self.assertEqual(code, 3)
        self.assertFalse(os.path.exists(out))

    def test_bad_root_and_binary_refused(self):
        code = rc.main(["wpt", "--root", os.path.join(self.td.name, "nope"),
                        "--bin", self.bin, "--tmpdir", self.td.name])
        self.assertEqual(code, 2)

    def test_checkpoint_resume_and_fingerprint_refusal(self):
        root = self.make_wpt_root()
        os.environ["FAKE_NO_PRELUDE"] = "1"
        self.addCleanup(os.environ.pop, "FAKE_NO_PRELUDE", None)
        self.set_mode("wpt-pass")
        out = os.path.join(self.td.name, "result.json")
        argv = ["wpt", "--root", root, "--bin", self.bin,
                "--tmpdir", self.td.name, "--out", out, "--jobs", "1"]
        self.assertEqual(rc.main(argv), 0)
        self.assertTrue(os.path.exists(out))
        # Checkpoint is removed on success; recreate a partial one by
        # running with a checkpoint left behind is simulated by writing a
        # header-only file with a wrong fingerprint: resume must refuse.
        import json as _json
        with open(out + ".partial.jsonl", "w") as f:
            f.write(_json.dumps({"fingerprint": {"mode": "wpt"}}) + "\n")
        self.assertEqual(rc.main(argv + ["--resume"]), 2)

    def test_resume_merges_checkpointed_files(self):
        root = self.make_wpt_root()
        pathlib.Path(root, "dom", "u.html").write_text(
            '<script src="/resources/testharness.js"></script>'
            '<script>test(function(){}, "b");</script>')
        os.environ["FAKE_NO_PRELUDE"] = "1"
        self.addCleanup(os.environ.pop, "FAKE_NO_PRELUDE", None)
        self.set_mode("wpt-pass")
        out = os.path.join(self.td.name, "result2.json")
        argv = ["wpt", "--root", root, "--bin", self.bin,
                "--tmpdir", self.td.name, "--out", out, "--jobs", "1"]
        real_run = rc.run_wpt_one
        calls = []

        def flaky(job):
            if job[0]["rel"] != "preflight.html":
                calls.append(job[0]["rel"])
                if len(calls) > 1:
                    raise KeyboardInterrupt
            return real_run(job)

        rc.run_wpt_one = flaky
        try:
            with self.assertRaises(KeyboardInterrupt):
                rc.main(argv)
        finally:
            rc.run_wpt_one = real_run
        self.assertTrue(os.path.exists(out + ".partial.jsonl"))
        self.assertEqual(rc.main(argv + ["--resume"]), 0)
        import json as _json
        data = _json.loads(pathlib.Path(out).read_text())
        self.assertEqual(data["summary"]["resumed_files"], 1)
        self.assertEqual(data["summary"]["pass"], 2)
        self.assertFalse(data["summary"]["binary_changed_during_run"])
        self.assertTrue(data["summary"]["preflight"]["ok"])


class TestShimFidelity(unittest.TestCase):
    def test_assert_equals_uses_same_value_only(self):
        # -0 vs +0 must fail like the real testharness same_value check;
        # a `|| a === b` fallback would let it pass.
        self.assertIn("if (!Object.is(a, b))", rc.SHIM)
        self.assertNotIn("!Object.is(a, b) && a !== b", rc.SHIM)

    def test_shim_and_real_markers_carry_nonce_placeholder(self):
        for text in (rc.SHIM, rc.REAL_SETUP):
            self.assertIn("__WPT_NONCE__", text)
            self.assertIsNone(re.search(r'"WPT(?:TEST|HARNESS|SUMMARY)\\t(?:PASS|FAIL|\d)', text))


if __name__ == "__main__":
    unittest.main(verbosity=2)
