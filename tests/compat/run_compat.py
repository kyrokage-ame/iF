#!/usr/bin/env python3
import argparse
import collections
import concurrent.futures
import datetime
import hashlib
import json
import os
import platform
import random
import re
import secrets
import signal
import subprocess
import sys
import tempfile
import threading
import time

SHIM = r"""
var __wptNonce = "__WPT_NONCE__";
var __wpt = {pass: 0, fail: 0, pending: 0, explicit: false, doneCalled: false, timer: null, checks: 0, reported: false, singleTest: null, promiseSetup: null, lastActivity: -1, loaded: false};
function __wptFmt(v) {
  if (typeof v === "string") return JSON.stringify(v);
  try { var s = String(v); return s.length > 200 ? s.slice(0, 200) : s; } catch (e) { return "?"; }
}
function __wptSchedule() {
  if (__wpt.reported || !__wpt.loaded) return;
  if (__wpt.timer !== null) clearTimeout(__wpt.timer);
  __wpt.timer = setTimeout(__wptCheck, 3600000);
}
function __wptCheck() {
  __wpt.timer = null;
  if (__wpt.reported || !__wpt.loaded) return;
  var activity = __wpt.pass + __wpt.fail;
  if (activity !== __wpt.lastActivity) { __wpt.lastActivity = activity; __wpt.checks = 0; }
  __wpt.checks++;
  if ((__wpt.pending > 0 || (__wpt.explicit && !__wpt.doneCalled)) && __wpt.checks < 100) { __wptSchedule(); return; }
  if (__wpt.pending > 0) {
    var pending = __wpt.pending;
    __wpt.pending = 0;
    for (var i = 0; i < pending; i++) {
      __wpt.fail++;
      console.log("WPTTEST\t" + __wptNonce + "\tFAIL\t<pending-async " + (i + 1) + "/" + pending + ">\tasync test never completed");
    }
  } else if (__wpt.explicit && !__wpt.doneCalled) {
    __wpt.fail++;
    console.log("WPTTEST\t" + __wptNonce + "\tFAIL\t<explicit-done-not-called>\tsetup({explicit_done:true}) without done()");
  }
  __wpt.reported = true;
  console.log("WPTHARNESS\t" + __wptNonce + "\t0\tshim");
  console.log("WPTSUMMARY\t" + __wptNonce + "\t" + __wpt.pass + "\t" + __wpt.fail);
}
function __wptRecord(ok, name, msg) {
  if (ok) { __wpt.pass++; console.log("WPTTEST\t" + __wptNonce + "\tPASS\t" + String(name).replace(/[\t\n\r]/g, " ")); }
  else { __wpt.fail++; console.log("WPTTEST\t" + __wptNonce + "\tFAIL\t" + String(name).replace(/[\t\n\r]/g, " ") + "\t" + String(msg || "").replace(/[\t\n\r]/g, " ").slice(0, 300)); }
  __wptSchedule();
}
function __wptFail(msg) { var e = new Error(msg || "assertion failed"); e.__wptAssertion = true; throw e; }
function __wptMakeTest(name) {
  var t = {name: name || "", cleanups: [], completed: false};
  t.step = function(fn) { return fn.call(t); };
  t.step_func = function(fn) { var self = this; return function() { try { return fn.apply(self, arguments); } catch (e) { self.__error = e; throw e; } }; };
  t.step_func_done = function(fn) { var self = this; return function() { try { if (fn) fn.apply(self, arguments); } catch (e) { self.__finish(e); return; } self.__finish(null); }; };
  t.done = function() { this.__finish(this.__error || null); };
  t.step_timeout = function(fn, ms) { var self = this; return setTimeout(function() { try { fn.call(self); } catch (e) { self.__finish(e); } }, ms); };
  t.step_wait_func = function(cond, msg, timeout, interval) {
    var self = this, tries = 0;
    return new Promise(function(resolve, reject) {
      (function poll() {
        var ok = false;
        try { ok = cond(); } catch (e) { reject(e); return; }
        if (ok) { resolve(); return; }
        if (++tries > 2000) { reject(new Error(msg || "step_wait_func timed out")); return; }
        setTimeout(poll, interval || 0);
      })();
    });
  };
  t.step_wait_func_done = function(cond, msg, timeout, interval) {
    var self = this;
    this.step_wait_func(cond, msg, timeout, interval).then(function() { self.__finish(self.__error || null); }, function(e) { self.__finish(e); });
  };
  t.add_cleanup = function(fn) { this.cleanups.push(fn); };
  t.unreached_func = function(msg) { var self = this; return function() { var e = new Error(msg || "unreached"); e.__wptAssertion = true; self.__error = e; throw e; }; };
  t.__finish = function(err) {
    if (this.completed) return;
    this.completed = true;
    for (var i = 0; i < this.cleanups.length; i++) { try { this.cleanups[i](); } catch (e) {} }
    if (this.__async) __wpt.pending--;
    __wptRecord(!err, this.name, err ? (err.name ? err.name + ": " : "") + (err.message || err) : "");
  };
  return t;
}
function test(fn, name) {
  var t = __wptMakeTest(name);
  try { fn(t); t.__finish(t.__error || null); } catch (e) { t.__finish(e); }
}
function async_test(fn, name) {
  if (typeof fn !== "function") { name = fn; fn = null; }
  var t = __wptMakeTest(name);
  t.__async = true;
  __wpt.pending++;
  __wptSchedule();
  if (fn) { try { fn(t); } catch (e) { t.__finish(e); } }
  return t;
}
function promise_test(fn, name) {
  var t = __wptMakeTest(name);
  t.__async = true;
  __wpt.pending++;
  __wptSchedule();
  if (__wpt.promiseSetup) {
    var setupPromise = __wpt.promiseSetup;
    __wpt.promiseSetup = setupPromise.then(function() { return __wptRunPromiseTest(t, fn); }, function(e) { t.__finish(e); });
    return t;
  }
  return __wptRunPromiseTest(t, fn);
}
function __wptRunPromiseTest(t, fn) {
  try {
    var p = fn(t);
    if (p && typeof p.then === "function") {
      p.then(function() { t.__finish(t.__error || null); }, function(e) { t.__finish(e || new Error("rejected")); });
    } else { t.__finish(t.__error || null); }
  } catch (e) { t.__finish(e); }
  return t;
}
function setup(fnOrOpts, maybeOpts) {
  var opts = (fnOrOpts && typeof fnOrOpts === "object") ? fnOrOpts : (maybeOpts || {});
  if (opts && opts.explicit_done) __wpt.explicit = true;
  if (opts && opts.single_test && !__wpt.singleTest) {
    __wpt.explicit = true;
    __wpt.singleTest = async_test(typeof document !== "undefined" && document.title ? document.title : "single_test");
  }
  if (typeof fnOrOpts === "function") fnOrOpts();
  __wptSchedule();
}
function promise_setup(fn, opts) {
  if (opts && opts.explicit_done) __wpt.explicit = true;
  __wpt.promiseSetup = Promise.resolve().then(function() { return fn(); });
  __wptSchedule();
}
function done() {
  __wpt.doneCalled = true;
  if (__wpt.singleTest && !__wpt.singleTest.completed) __wpt.singleTest.__finish(__wpt.singleTest.__error || null);
  __wptSchedule();
}
function format_value(v) {
  if (typeof v === "string") return JSON.stringify(v);
  if (v === null || v === undefined || typeof v === "number" || typeof v === "boolean") return String(v);
  try { var s = Object.prototype.toString.call(v); return s; } catch (e) { return "?"; }
}
function step_timeout(fn, ms) { return setTimeout(fn, ms); }
function generate_tests(fn, cases) {
  for (var i = 0; i < cases.length; i++) {
    (function(c) { test(function() { fn.apply(null, c.slice(1)); }, c[0]); })(cases[i]);
  }
}
function assert_true(v, msg) { if (v !== true) __wptFail((msg || "") + " expected true, got " + __wptFmt(v)); }
function assert_false(v, msg) { if (v !== false) __wptFail((msg || "") + " expected false, got " + __wptFmt(v)); }
function assert_equals(a, b, msg) { if (!Object.is(a, b)) __wptFail((msg || "") + " expected " + __wptFmt(b) + ", got " + __wptFmt(a)); }
function assert_not_equals(a, b, msg) { if (Object.is(a, b)) __wptFail((msg || "") + " expected values to differ, both " + __wptFmt(a)); }
function assert_array_equals(a, b, msg) {
  if (!a || !b || a.length !== b.length) __wptFail((msg || "") + " array length mismatch");
  for (var i = 0; i < a.length; i++) if (!Object.is(a[i], b[i])) __wptFail((msg || "") + " array[" + i + "] expected " + __wptFmt(b[i]) + ", got " + __wptFmt(a[i]));
}
function assert_approx_equals(a, b, eps, msg) { if (!(Math.abs(a - b) <= eps)) __wptFail((msg || "") + " expected approx " + b + ", got " + a); }
function assert_in_array(v, arr, msg) { if (arr.indexOf(v) < 0) __wptFail((msg || "") + " " + __wptFmt(v) + " not in array"); }
function assert_regexp_match(s, re, msg) { if (!re.test(s)) __wptFail((msg || "") + " " + __wptFmt(s) + " does not match " + re); }
function assert_class_string(obj, cls, msg) {
  var s = Object.prototype.toString.call(obj);
  if (s !== "[object " + cls + "]") __wptFail((msg || "") + " expected [object " + cls + "], got " + s);
}
function assert_own_property(obj, prop, msg) { if (!Object.prototype.hasOwnProperty.call(obj, prop)) __wptFail((msg || "") + " missing own property " + prop); }
function assert_inherits(obj, prop, msg) { if (!(prop in obj)) __wptFail((msg || "") + " missing inherited property " + prop); }
function assert_idl_attribute(obj, prop, msg) { if (!(prop in obj)) __wptFail((msg || "") + " missing IDL attribute " + prop); }
function assert_readonly(obj, prop, msg) {
  var before = obj[prop];
  try { obj[prop] = before + "__changed"; } catch (e) {}
  if (obj[prop] !== before) { try { obj[prop] = before; } catch (e) {} __wptFail((msg || "") + " property " + prop + " is writable"); }
}
function assert_unreached(msg) { __wptFail(msg || "unreached"); }
function assert_throws_js(ctor, fn, msg) {
  try { fn(); } catch (e) {
    if (e instanceof ctor) return;
    __wptFail((msg || "") + " expected " + (ctor && ctor.name) + ", got " + (e && e.name) + ": " + (e && e.message));
  }
  __wptFail((msg || "") + " expected " + (ctor && ctor.name) + ", nothing thrown");
}
function assert_throws_dom(name, fn, msg) {
  try { fn(); } catch (e) {
    if (e && e.name === name) return;
    __wptFail((msg || "") + " expected DOMException " + name + ", got " + (e && e.name) + ": " + (e && e.message));
  }
  __wptFail((msg || "") + " expected DOMException " + name + ", nothing thrown");
}
function assert_throws_exactly(value, fn, msg) {
  try { fn(); } catch (e) { if (Object.is(e, value)) return; __wptFail((msg || "") + " wrong thrown value " + __wptFmt(e)); }
  __wptFail((msg || "") + " expected throw, nothing thrown");
}
var __wptDomCodes = {1:"IndexSizeError",2:"HierarchyRequestError",3:"WrongDocumentError",4:"InvalidCharacterError",5:"NoModificationAllowedError",6:"NotFoundError",7:"NotSupportedError",8:"InUseAttributeError",9:"InvalidStateError",10:"SyntaxError",11:"InvalidModificationError",12:"NamespaceError",13:"InvalidAccessError",14:"TypeMismatchError",15:"SecurityError",16:"NetworkError",17:"AbortError",18:"URLMismatchError",19:"QuotaExceededError",20:"TimeoutError",21:"InvalidNodeTypeError",22:"DataCloneError"};
function assert_throws(code, fn, msg) { assert_throws_dom(__wptDomCodes[code] || String(code), fn, msg); }
function assert_any(check, cases, msg) {
  for (var i = 0; i < cases.length; i++) { try { check.apply(null, cases[i]); return; } catch (e) {} }
  __wptFail(msg || "assert_any: no case passed");
}
function assert_implements(cond, msg) { if (!cond) __wptFail(msg || "assert_implements: not implemented"); }
function assert_implements_optional(cond, msg) { if (!cond) __wptFail(msg || "assert_implements_optional: not implemented"); }
function assert_object_equals(a, b, msg) {
  if (typeof a !== "object" || a === null || typeof b !== "object" || b === null) __wptFail((msg || "") + " assert_object_equals: not objects");
  var ka = Object.keys(a), kb = Object.keys(b);
  if (ka.length !== kb.length) __wptFail((msg || "") + " assert_object_equals: key count " + ka.length + " != " + kb.length);
  for (var i = 0; i < ka.length; i++) {
    if (!Object.prototype.hasOwnProperty.call(b, ka[i])) __wptFail((msg || "") + " assert_object_equals: missing key " + ka[i]);
    var va = a[ka[i]], vb = b[ka[i]];
    if (typeof va === "object" && va !== null && typeof vb === "object" && vb !== null) assert_object_equals(va, vb, msg);
    else if (!Object.is(va, vb)) __wptFail((msg || "") + " assert_object_equals: key " + ka[i] + " expected " + __wptFmt(vb) + ", got " + __wptFmt(va));
  }
}
function assert_array_approx_equals(a, b, eps, msg) {
  if (!a || !b || a.length !== b.length) __wptFail((msg || "") + " array length mismatch");
  for (var i = 0; i < a.length; i++) if (!(Math.abs(a[i] - b[i]) <= eps)) __wptFail((msg || "") + " array[" + i + "] expected approx " + b[i] + ", got " + a[i]);
}
function assert_less_than(a, b, msg) { if (!(a < b)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " < " + __wptFmt(b)); }
function assert_greater_than(a, b, msg) { if (!(a > b)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " > " + __wptFmt(b)); }
function assert_less_than_equal(a, b, msg) { if (!(a <= b)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " <= " + __wptFmt(b)); }
function assert_greater_than_equal(a, b, msg) { if (!(a >= b)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " >= " + __wptFmt(b)); }
function assert_between_exclusive(a, lo, hi, msg) { if (!(a > lo && a < hi)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " between " + lo + " and " + hi); }
function assert_between_inclusive(a, lo, hi, msg) { if (!(a >= lo && a <= hi)) __wptFail((msg || "") + " expected " + __wptFmt(a) + " between " + lo + " and " + hi + " inclusive"); }
function assert_not_own_property(obj, prop, msg) { if (Object.prototype.hasOwnProperty.call(obj, prop)) __wptFail((msg || "") + " unexpected own property " + prop); }
function assert_throws_quotaexceedederror(fn, msg) { assert_throws_dom("QuotaExceededError", fn, msg); }
function promise_rejects_js(t, ctor, promise, msg) {
  return Promise.resolve(promise).then(function() { __wptFail((msg || "") + " expected rejection with " + (ctor && ctor.name)); },
    function(e) { if (!(e instanceof ctor)) __wptFail((msg || "") + " expected " + (ctor && ctor.name) + ", got " + (e && e.name)); });
}
function promise_rejects_dom(t, name, promise, msg) {
  return Promise.resolve(promise).then(function() { __wptFail((msg || "") + " expected rejection with " + name); },
    function(e) { if (!e || e.name !== name) __wptFail((msg || "") + " expected DOMException " + name + ", got " + (e && e.name)); });
}
function promise_rejects_exactly(t, value, promise, msg) {
  return Promise.resolve(promise).then(function() { __wptFail((msg || "") + " expected rejection"); },
    function(e) { if (!Object.is(e, value)) __wptFail((msg || "") + " wrong rejection value " + __wptFmt(e)); });
}
if (typeof window !== "undefined" && window.addEventListener) {
  window.addEventListener("load", function() { __wpt.loaded = true; __wptSchedule(); });
} else {
  __wpt.loaded = true;
}
__wptSchedule();
"""

# Appended to the real testharness.js in the same script element.
# Illca drains every timer after each script regardless of delay, so the
# harness 10s timeout would fire before the test script runs and complete the
# harness with zero tests. explicit_timeout is the testharness API for runners
# that provide their own timeout; the watchdog below calls timeout() after
# load once test activity has been stable for 100 watchdog ticks. The tick
# delay is deliberately huge: Illca fires timers in delay order with no
# clock, so a small-delay watchdog would starve longer test timers, while a
# huge-delay tick only runs once no shorter test timer remains.
REAL_SETUP = r"""
;(function() {
  var __wptNonce = "__WPT_NONCE__";
  function clean(s) { return String(s === null || s === undefined ? "" : s).replace(/[\t\n\r]/g, " ").slice(0, 300); }
  if (typeof add_completion_callback !== "function" || typeof setup !== "function") {
    console.log("WPTHARNESS\t" + __wptNonce + "\t1\ttestharness.js did not expose setup/add_completion_callback");
    console.log("WPTSUMMARY\t" + __wptNonce + "\t0\t0");
    return;
  }
  if (window.__wptRealSetup) return;
  window.__wptRealSetup = true;
  try { setup({explicit_timeout: true, output: false}); } catch (e) {
    console.log("WPTHARNESS\t" + __wptNonce + "\t1\tsetup failed: " + clean(e && e.message || e));
    console.log("WPTSUMMARY\t" + __wptNonce + "\t0\t0");
    return;
  }
  var done = false, activity = 0, stable = 0, started = false, printed = {}, printedPass = 0, printedFail = 0;
  function printTest(t) {
    if (printed[t.index]) return;
    printed[t.index] = true;
    if (t.status === 0) { printedPass++; console.log("WPTTEST\t" + __wptNonce + "\tPASS\t" + clean(t.name)); }
    else { printedFail++; console.log("WPTTEST\t" + __wptNonce + "\tFAIL\t" + clean(t.name) + "\tstatus=" + t.status + " " + clean(t.message)); }
  }
  if (typeof add_test_state_callback === "function") add_test_state_callback(function() { activity++; });
  if (typeof add_result_callback === "function") add_result_callback(function(t) { activity++; printTest(t); });
  add_completion_callback(function(tests, harnessStatus) {
    if (done) return;
    done = true;
    var p = 0, f = 0;
    for (var i = 0; i < tests.length; i++) {
      printTest(tests[i]);
      if (tests[i].status === 0) p++; else f++;
    }
    console.log("WPTHARNESS\t" + __wptNonce + "\t" + (harnessStatus ? harnessStatus.status : 1) + "\t" + clean(harnessStatus && harnessStatus.message));
    console.log("WPTSUMMARY\t" + __wptNonce + "\t" + p + "\t" + f);
  });
  function tick() {
    if (done) return;
    var before = activity;
    setTimeout(function() {
      if (done) return;
      if (activity !== before) stable = 0; else stable++;
      if (stable >= 100) {
        try { timeout(); } catch (e) {}
        if (!done) {
          done = true;
          console.log("WPTHARNESS\t" + __wptNonce + "\t2\twatchdog: no completion after load and 100 stable watchdog ticks");
          console.log("WPTSUMMARY\t" + __wptNonce + "\t" + printedPass + "\t" + printedFail);
        }
        return;
      }
      tick();
    }, 3600000);
  }
  window.addEventListener("load", function() {
    if (!started) { started = true; tick(); }
  });
})();
"""


def read_text(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def category(rel, depth=2):
    parts = rel.split(os.sep)
    return "/".join(parts[:depth]) if len(parts) > depth else "/".join(parts[:-1]) or "."


def stratified_sample(items, sample, seed):
    if sample <= 0 or sample >= len(items):
        return list(items)
    groups = collections.defaultdict(list)
    for it in items:
        groups[it["category"]].append(it)
    rng = random.Random(seed)
    for g in groups.values():
        rng.shuffle(g)
    quotas = {}
    remainders = []
    total = len(items)
    for name, g in groups.items():
        exact = sample * len(g) / total
        quotas[name] = min(len(g), int(exact))
        remainders.append((exact - int(exact), name))
    left = sample - sum(quotas.values())
    # A group whose quota is already capped at its size cannot take its
    # remainder slot; keep cycling so the sample size is actually reached
    # instead of silently returning fewer files than requested.
    order = [name for _, name in sorted(remainders, reverse=True)]
    while left > 0:
        progressed = False
        for name in order:
            if left <= 0:
                break
            if quotas[name] < len(groups[name]):
                quotas[name] += 1
                left -= 1
                progressed = True
        if not progressed:
            break
    chosen = []
    for name, g in groups.items():
        chosen.extend(g[: quotas[name]])
    chosen.sort(key=lambda x: x["rel"])
    return chosen


OUTPUT_HEAD_BYTES = 1_000_000
OUTPUT_TAIL_BYTES = 65_536


def _read_capped(stream, sink):
    """Keep the head and tail of a stream; a test printing in a loop until
    the timeout must not OOM the runner during a full measurement. The tail
    is where the WPT summary / async completion markers live."""
    head = bytearray()
    tail = bytearray()
    total = 0
    while True:
        chunk = os.read(stream.fileno(), 65536)
        if not chunk:
            break
        total += len(chunk)
        if len(head) < OUTPUT_HEAD_BYTES:
            head += chunk[: OUTPUT_HEAD_BYTES - len(head)]
        tail += chunk
        if len(tail) > OUTPUT_TAIL_BYTES:
            del tail[: len(tail) - OUTPUT_TAIL_BYTES]
    truncated = total > len(head)
    if truncated:
        text = (bytes(head) + b"\n...[output truncated]...\n" + bytes(tail))
    else:
        text = bytes(head)
    sink.append((text.decode("utf-8", "replace"), truncated))


def run_process(argv, timeout):
    """Returns (returncode or None on timeout, stdout, stderr, truncated)."""
    proc = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            start_new_session=True)
    out_sink, err_sink = [], []
    threads = [threading.Thread(target=_read_capped, args=(proc.stdout, out_sink), daemon=True),
               threading.Thread(target=_read_capped, args=(proc.stderr, err_sink), daemon=True)]
    for t in threads:
        t.start()
    try:
        rc = proc.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        # Kill the whole process group: a timed-out engine left spinning
        # would steal CPU from the parallel jobs and cascade timeouts.
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            proc.kill()
        proc.wait()
        rc = None
    for t in threads:
        t.join(timeout=5)
    out, out_trunc = out_sink[0] if out_sink else ("", False)
    err, err_trunc = err_sink[0] if err_sink else ("", False)
    return rc, out, err, out_trunc or err_trunc


# The engine injects its own JS preludes (xhr / webapi / glue / mobile)
# before page or test code and reports a failure of one of them on stderr as
# "<name> prelude error: ...". That line is an engine defect and is recorded
# per result, but it must never decide the test outcome: left in, its
# "SyntaxError" made every test262 failure classify as syntax and could make
# a negative SyntaxError test pass without the test throwing at all, and it
# occupied the WPT detail field of every file. Strip the lines from the text
# used for classification and detail, and surface them separately instead.
PRELUDE_ERROR_RE = re.compile(r"^(?:mobile|xhr|webapi|glue) prelude error:.*$")


def strip_prelude_errors(text):
    kept = []
    prelude = []
    for line in (text or "").splitlines():
        if PRELUDE_ERROR_RE.match(line.strip()):
            prelude.append(line.strip()[:300])
        else:
            kept.append(line)
    return "\n".join(kept), prelude


ERROR_LINE_RE = re.compile(r"^error: ((?:[A-Za-z_$][\w$]*?)?Error)\b", re.M)


def thrown_error_name(stderr_clean):
    """Error type from the engine's own `error: <Name>: ...` stderr line.

    Stdout is never consulted: a test may print an error name (or run-js may
    print the completion value) without that error having been thrown.
    """
    m = ERROR_LINE_RE.search(stderr_clean or "")
    return m.group(1) if m else None


def classify_error(stderr_clean):
    name = thrown_error_name(stderr_clean)
    labels = {
        "Test262Error": "assertion",
        "SyntaxError": "syntax",
        "ReferenceError": "reference",
        "TypeError": "type",
        "RangeError": "range",
        "URIError": "uri",
        "EvalError": "eval",
        "AggregateError": "aggregate",
        "Error": "assertion-or-generic-error",
    }
    if name in labels:
        return labels[name]
    if name:
        return "other-error:" + name
    if (stderr_clean or "").strip():
        return "unclassified-error"
    return "silent-error"


def parse_frontmatter(src):
    meta = {"flags": [], "includes": [], "features": [], "negative_type": None, "negative_phase": None}
    m = re.search(r"/\*---(.*?)---\*/", src, re.S)
    if not m:
        return meta
    body = m.group(1)
    for key in ("flags", "includes", "features"):
        mm = re.search(r"^" + key + r":\s*\[(.*?)\]", body, re.M | re.S)
        if mm:
            meta[key] = [x.strip().strip("'\"") for x in mm.group(1).split(",") if x.strip()]
        else:
            mm = re.search(r"^" + key + r":\s*\n((?:\s+-\s+.*\n?)+)", body, re.M)
            if mm:
                meta[key] = [re.sub(r"^\s+-\s+", "", x).strip().strip("'\"")
                             for x in mm.group(1).strip().splitlines() if x.strip()]
    neg = re.search(r"^negative:\s*\n((?:\s+.*\n?)+)", body, re.M)
    if neg:
        t = re.search(r"type:\s*(\S+)", neg.group(1))
        ph = re.search(r"phase:\s*(\S+)", neg.group(1))
        if t:
            meta["negative_type"] = t.group(1)
        if ph:
            meta["negative_phase"] = ph.group(1)
    return meta


def discover_test262(root):
    test_root = os.path.join(root, "test")
    items = []
    skipped = collections.Counter()
    for dirpath, dirnames, filenames in os.walk(test_root):
        dirnames.sort()
        for fn in sorted(filenames):
            if "_FIXTURE" in fn:
                skipped["fixture"] += 1
                continue
            if not fn.endswith(".js"):
                # e.g. an upstream file whose name lost its dot before "js":
                # counted, not silently dropped from the denominator story.
                skipped["non-js-file"] += 1
                continue
            path = os.path.join(dirpath, fn)
            rel = os.path.relpath(path, root)
            items.append({"path": path, "rel": rel, "category": category(os.path.relpath(path, test_root), 2)})
    return items, skipped


def run_test262_one(job):
    item, binary, root, timeout, variants_mode, tmpdir = job
    src = read_text(item["path"])
    meta = parse_frontmatter(src)
    flags = set(meta["flags"])
    base = {"rel": item["rel"], "category": item["category"], "flags": sorted(flags),
            "features": meta["features"], "negative_type": meta["negative_type"],
            "uses_262": "$262" in src}
    if "module" in flags:
        return [dict(base, variant="module", status="skip", reason="module-flag",
                     prelude_errors=[], prelude_error_count=0)]
    if "onlyStrict" in flags:
        variants = ["strict"]
    elif "noStrict" in flags or "raw" in flags:
        variants = ["sloppy"]
    elif variants_mode == "both":
        variants = ["sloppy", "strict"]
    elif variants_mode == "strict":
        variants = ["strict"]
    else:
        variants = ["sloppy"]
    harness = ""
    if "raw" not in flags:
        parts = ["var print = function(x) { console.log(x); };\n"]
        for name in ["sta.js", "assert.js"]:
            p = os.path.join(root, "harness", name)
            if os.path.exists(p):
                parts.append(read_text(p))
            else:
                # Without the harness, tests that never call assert would
                # pass vacuously; a wrong --root must not produce numbers.
                return [dict(base, variant=v, status="error",
                             reason="missing-harness:" + name,
                             prelude_errors=[], prelude_error_count=0)
                        for v in variants]
        includes = list(meta["includes"])
        if "async" in flags and "doneprintHandle.js" not in includes:
            includes.append("doneprintHandle.js")
        for name in includes:
            p = os.path.join(root, "harness", name)
            if os.path.exists(p):
                parts.append(read_text(p))
            else:
                return [dict(base, variant=v, status="error", reason="missing-include:" + name,
                             prelude_errors=[], prelude_error_count=0) for v in variants]
        harness = "\n".join(parts) + "\n"
    results = []
    for variant in variants:
        code = harness + src
        if variant == "strict":
            code = '"use strict";\n' + code
        with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False, encoding="utf-8",
                                         dir=tmpdir) as f:
            f.write(code)
            tmp = f.name
        try:
            rc, out, err, truncated = run_process([binary, "run-js", tmp], timeout)
        finally:
            os.unlink(tmp)
        err_clean, prelude_errors = strip_prelude_errors(err)
        out_clean, prelude_out = strip_prelude_errors(out)
        prelude_errors = prelude_errors + prelude_out
        detail = (err_clean.strip().splitlines() or [""])[0][:300]
        if rc is None:
            status, reason = "fail", "timeout"
        elif rc < 0:
            status, reason = "fail", "crash"
        elif rc == 2 and err_clean.startswith("usage:"):
            status, reason = "error", "runner-usage-exit"
        elif meta["negative_type"]:
            expected = meta["negative_type"]
            thrown = thrown_error_name(err_clean)
            if rc == 0:
                status, reason = "fail", "negative-not-thrown"
            elif thrown == expected:
                status, reason = "pass", ""
            elif thrown is None:
                status, reason = "fail", "negative-unclassified-error"
            else:
                status, reason = "fail", "negative-wrong-error:" + classify_error(err_clean)
        elif rc == 0 and thrown_error_name(err_clean):
            # The engine reported an uncaught error on stderr but exited 0;
            # that is not a clean pass.
            status, reason = "fail", "exit-zero-with-error-line"
        elif "async" in flags:
            # doneprintHandle prints the marker as its own line; a substring
            # inside other output is not a completion signal.
            out_lines = [line.strip() for line in out_clean.splitlines()]
            async_failed = any(line.startswith("Test262:AsyncTestFailure")
                               for line in out_lines)
            async_complete = "Test262:AsyncTestComplete" in out_lines
            if async_failed:
                status, reason = "fail", "async-failure"
            elif async_complete and rc == 0:
                status, reason = "pass", ""
            elif async_complete:
                status, reason = "fail", "async-complete-but-exit-nonzero"
            elif rc != 0:
                status, reason = "fail", classify_error(err_clean)
            else:
                status, reason = "fail", "async-incomplete"
        elif rc == 0:
            status, reason = "pass", ""
        else:
            status, reason = "fail", classify_error(err_clean)
        results.append(dict(base, variant=variant, status=status, reason=reason,
                            exit_code=rc, detail=detail,
                            output_truncated=truncated,
                            prelude_errors=prelude_errors[:3],
                            prelude_error_count=len(prelude_errors)))
    return results


def discover_wpt(root):
    items = []
    skipped = collections.Counter()
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = os.path.relpath(dirpath, root)
        parts = [] if rel_dir == "." else rel_dir.split(os.sep)
        if parts and parts[0] in (".git", "resources"):
            dirnames[:] = []
            continue
        if "support" in parts:
            dirnames[:] = []
            continue
        dirnames.sort()
        for fn in sorted(filenames):
            low = fn.lower()
            # Test forms this runner does not execute are counted, not
            # silently dropped from the denominator story: .any.js /
            # .window.js / .worker.js need a generated harness page (and a
            # worker realm), .xhtml/.xht need an XML parser path.
            for suffix, label in ((".any.js", "any-js-not-run"),
                                  (".window.js", "window-js-not-run"),
                                  (".worker.js", "worker-js-not-run"),
                                  (".xhtml", "xhtml-not-run"),
                                  (".xht", "xhtml-not-run")):
                if low.endswith(suffix):
                    skipped[label] += 1
                    break
            else:
                if low.endswith((".svg", ".xml")):
                    # Some .svg/.xml files are real testharness tests (the
                    # rest are fixtures). This runner renders HTML only, so
                    # count the tests instead of dropping them silently.
                    try:
                        if "testharness" in read_text(os.path.join(dirpath, fn)):
                            skipped["svg-not-run" if low.endswith(".svg")
                                    else "xml-not-run"] += 1
                    except OSError:
                        pass
                    continue
                if not (low.endswith(".html") or low.endswith(".htm")):
                    continue
                path = os.path.join(dirpath, fn)
                rel = os.path.relpath(path, root)
                if "-manual" in low:
                    skipped["manual"] += 1
                    continue
                if ".sub." in low:
                    skipped["substitution"] += 1
                    continue
                if "tentative" in parts or ".tentative." in low:
                    skipped["tentative"] += 1
                    continue
                # .https. / .h2. tests are specified to run on an https /
                # HTTP/2 origin; running them from file:// measures a
                # different condition, so they are skipped and counted.
                if ".https." in low:
                    skipped["https-required"] += 1
                    continue
                if ".h2." in low:
                    skipped["h2-required"] += 1
                    continue
                items.append({"path": path, "rel": rel, "category": category(rel, 2)})
    return items, skipped


SCRIPT_RE = re.compile(r"<script\b([^>]*)>(.*?)</script\s*>", re.I | re.S)
SRC_RE = re.compile(r"""\bsrc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))""", re.I)
TYPE_RE = re.compile(r"""\btype\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))""", re.I)


def inline_script(code, module=False):
    tag = '<script type="module">' if module else "<script>"
    return tag + "\n" + code.replace("</script", "<\\/script") + "\n</script>"


def run_wpt_one(job):
    item, binary, root, timeout, harness_mode, tmpdir = job
    html = read_text(item["path"])
    # Constructs this runner does not transform: subframe documents and
    # workers are not loaded from file:// the way a WPT server would serve
    # them. Recorded per file so no-summary/timeout files can be told apart
    # from plain engine failures; the status itself is not softened.
    untransformed = []
    if re.search(r"<iframe\b[^>]*\bsrc\s*=", html, re.I):
        untransformed.append("iframe-src")
    if re.search(r"\bnew\s+(?:Shared)?Worker\s*\(", html):
        untransformed.append("worker")
    base = {"rel": item["rel"], "category": item["category"],
            "untransformed": untransformed}
    if "testharness.js" not in html:
        return dict(base, status="skip", reason="no-testharness", sub_pass=0, sub_fail=0, failures=[],
                    missing_support=[], detail="", harness_status=None, harness_message="",
                    script_errors=[], summary_present=False, summary_mismatch=False,
                    prelude_errors=[], prelude_error_count=0, transformed_scripts={},
                    output_truncated=False)
    missing = []
    transformed_scripts = collections.Counter()
    nonce = secrets.token_hex(6)

    def replace(m):
        attrs, body = m.group(1), m.group(2)
        tm = TYPE_RE.search(attrs)
        typ = ""
        if tm:
            typ = next((g for g in tm.groups() if g), "").lower()
        if typ and typ not in ("text/javascript", "application/javascript", "module"):
            return m.group(0)
        sm = SRC_RE.search(attrs)
        if not sm:
            return m.group(0)
        src = next((g for g in sm.groups() if g), "")
        name = os.path.basename(src.split("?")[0])
        # Inlining an external script drops async/defer timing (both are
        # ignored on inline scripts in browsers too); count how often the
        # transformation changes execution timing instead of hiding it.
        if re.search(r"\basync\b", attrs, re.I):
            transformed_scripts["async-inlined"] += 1
        if re.search(r"\bdefer\b", attrs, re.I):
            transformed_scripts["defer-inlined"] += 1
        if typ == "module":
            transformed_scripts["module-inlined"] += 1
        if name in ("testharness.js", "testharnessreport.js"):
            if harness_mode == "shim":
                return inline_script(SHIM.replace("__WPT_NONCE__", nonce)) if name == "testharness.js" else ""
            real = os.path.join(root, "resources", name)
            if not os.path.exists(real):
                missing.append(src)
                return ""
            code = read_text(real)
            if name == "testharness.js":
                code += "\n" + REAL_SETUP.replace("__WPT_NONCE__", nonce)
            return inline_script(code)
        if src.startswith(("http://", "https://", "//")):
            missing.append(src)
            return ""
        if src.startswith("/"):
            target = os.path.join(root, src.lstrip("/").split("?")[0])
        else:
            target = os.path.normpath(os.path.join(os.path.dirname(item["path"]), src.split("?")[0]))
        if os.path.exists(target):
            return inline_script(read_text(target), module=(typ == "module"))
        missing.append(src)
        return ""

    transformed = SCRIPT_RE.sub(replace, html)
    with tempfile.TemporaryDirectory(dir=tmpdir) as td:
        page = os.path.join(td, "page.html")
        ppm = os.path.join(td, "out.ppm")
        with open(page, "w", encoding="utf-8") as f:
            f.write(transformed)
        rc, out, err, truncated = run_process(
            [binary, "render", page, "--out", ppm, "--width", "800", "--height", "600", "--run-scripts"],
            timeout)
    err_clean, prelude_errors = strip_prelude_errors(err)
    out_clean, prelude_out = strip_prelude_errors(out)
    prelude_errors = prelude_errors + prelude_out
    sub_pass = sub_fail = 0
    failures = []
    summary = None
    summary_count = 0
    harness_status = None
    harness_message = ""
    harness_count = 0
    # Marker lines must carry this file's nonce, so test output that merely
    # contains "WPTTEST"/"WPTSUMMARY" text cannot forge results.
    for line in out_clean.splitlines():
        fields = line.split("\t")
        if len(fields) >= 4 and fields[0] == "WPTTEST" and fields[1] == nonce:
            if fields[2] == "PASS":
                sub_pass += 1
            elif fields[2] == "FAIL":
                sub_fail += 1
                if len(failures) < 10:
                    failures.append({"name": fields[3], "detail": fields[4] if len(fields) > 4 else ""})
        elif len(fields) >= 3 and fields[0] == "WPTHARNESS" and fields[1] == nonce:
            harness_count += 1
            try:
                harness_status = int(fields[2])
            except ValueError:
                harness_status = None
            harness_message = fields[3] if len(fields) > 3 else ""
        elif len(fields) == 4 and fields[0] == "WPTSUMMARY" and fields[1] == nonce:
            summary_count += 1
            try:
                summary = (int(fields[2]), int(fields[3]))
            except ValueError:
                pass
    script_errors = [line.strip()[:300] for line in err_clean.splitlines()
                     if line.startswith(("script error", "script fetch failed"))]
    detail = (script_errors or err_clean.strip().splitlines() or [""])[0][:300]
    summary_mismatch = bool(summary is not None and summary != (sub_pass, sub_fail))
    if rc is None:
        status, reason = "fail", "timeout"
    elif rc < 0:
        status, reason = "fail", "crash"
    elif rc != 0 and "cannot write" in err_clean:
        # The render output file could not be written (e.g. full tmpfs):
        # an infrastructure failure, not an engine test result.
        status, reason = "error", "infra-render-output"
    elif summary is None:
        status, reason = "fail", "no-summary" if (sub_pass + sub_fail) else "no-results"
    elif summary_count > 1 or harness_count > 1 or summary_mismatch:
        status, reason = "fail", "summary-mismatch"
    elif harness_status is None:
        status, reason = "fail", "harness-status-missing"
    elif sub_fail > 0:
        status, reason = "fail", "subtest-failure"
    elif missing:
        status, reason = "fail", "missing-support"
    elif script_errors:
        status, reason = "fail", "script-error"
    elif harness_status != 0:
        status = "fail"
        reason = {1: "harness-error", 2: "harness-timeout", 3: "harness-precondition"}.get(
            harness_status, "harness-error")
    elif sub_pass == 0:
        status, reason = "fail", "no-results"
    elif rc != 0:
        status, reason = "fail", "render-exit-nonzero"
    else:
        status, reason = "pass", ""
    return dict(base, status=status, reason=reason, exit_code=rc, sub_pass=sub_pass,
                sub_fail=sub_fail, failures=failures, missing_support=missing, detail=detail,
                harness_status=harness_status, harness_message=harness_message,
                script_errors=script_errors[:5], summary_present=summary is not None,
                summary_mismatch=summary_mismatch,
                prelude_errors=prelude_errors[:3],
                prelude_error_count=len(prelude_errors),
                output_truncated=truncated,
                transformed_scripts=dict(transformed_scripts))

def summarize(mode, discovered, skipped_discovery, selected, results):
    counts = collections.Counter(r["status"] for r in results)
    executed = counts["pass"] + counts["fail"]
    reasons = collections.Counter(r["reason"].split(":")[0] for r in results if r["status"] == "fail" and r.get("reason"))
    skip_reasons = collections.Counter(r.get("reason", "") for r in results if r["status"] == "skip")
    by_cat = {}
    for r in results:
        c = by_cat.setdefault(r["category"], collections.Counter())
        c[r["status"]] += 1
        if mode == "wpt":
            c["sub_pass"] += r.get("sub_pass", 0)
            c["sub_fail"] += r.get("sub_fail", 0)
    summary = {
        "mode": mode,
        "discovered_files": discovered,
        "discovery_skipped": dict(skipped_discovery),
        "selected_files": selected,
        "result_records": len(results),
        "pass": counts["pass"],
        "fail": counts["fail"],
        "skip": counts["skip"],
        "error": counts["error"],
        "executed": executed,
        "pass_rate_executed": round(100.0 * counts["pass"] / executed, 2) if executed else None,
        # error records (missing include, infra) are outside the executed
        # denominator; this rate keeps them visible instead of flattering it.
        "pass_rate_including_errors": round(
            100.0 * counts["pass"] / (executed + counts["error"]), 2)
        if executed + counts["error"] else None,
        # Engine prelude failures are stripped from classification but
        # counted here; pass_clean is passes with no prelude error at all.
        "records_with_prelude_error": sum(1 for r in results if r.get("prelude_error_count")),
        "prelude_error_lines": sum(r.get("prelude_error_count", 0) for r in results),
        "pass_with_prelude_error": sum(
            1 for r in results if r["status"] == "pass" and r.get("prelude_error_count")),
        "pass_clean": sum(
            1 for r in results if r["status"] == "pass" and not r.get("prelude_error_count")),
        "prelude_error_samples": dict(collections.Counter(
            line for r in results for line in r.get("prelude_errors", [])).most_common(5)),
        "failure_reasons": dict(reasons.most_common()),
        "skip_reasons": dict(skip_reasons.most_common()),
        "output_truncated_records": sum(
            1 for r in results if r.get("output_truncated")),
        "by_category": {k: dict(v) for k, v in sorted(by_cat.items())},
    }
    if mode == "test262":
        # Record rate mixes sloppy/strict variants; also give the file rate
        # (a file counts only when every executed variant passes).
        per_file = collections.defaultdict(list)
        for r in results:
            per_file[r["rel"]].append(r)
        files_executed = files_all_pass = files_any_fail = files_skip_only = 0
        for recs in per_file.values():
            executed_recs = [r for r in recs if r["status"] in ("pass", "fail")]
            if not executed_recs:
                files_skip_only += 1
                continue
            files_executed += 1
            if all(r["status"] == "pass" for r in executed_recs):
                files_all_pass += 1
            if any(r["status"] == "fail" for r in executed_recs):
                files_any_fail += 1
        summary["files_with_records"] = len(per_file)
        summary["files_executed"] = files_executed
        summary["files_all_variants_pass"] = files_all_pass
        summary["files_any_variant_fail"] = files_any_fail
        summary["files_skip_only"] = files_skip_only
        summary["file_pass_rate"] = (
            round(100.0 * files_all_pass / files_executed, 2)
            if files_executed else None)
        summary["records_using_262"] = sum(
            1 for r in results if r.get("uses_262"))
        summary["fail_records_using_262"] = sum(
            1 for r in results if r.get("uses_262") and r["status"] == "fail")
        summary["failure_features"] = dict(collections.Counter(
            feat for r in results if r["status"] == "fail"
            for feat in r.get("features", [])).most_common(30))
    if mode == "wpt":
        sp = sum(r.get("sub_pass", 0) for r in results)
        sf = sum(r.get("sub_fail", 0) for r in results)
        summary["subtests_pass"] = sp
        summary["subtests_fail"] = sf
        summary["subtest_pass_rate"] = round(100.0 * sp / (sp + sf), 2) if sp + sf else None
        executed_results = [r for r in results if r["status"] in ("pass", "fail")]
        summary["files_with_summary"] = sum(1 for r in executed_results if r.get("summary_present"))
        summary["files_with_subtest_results"] = sum(
            1 for r in executed_results if r.get("sub_pass", 0) + r.get("sub_fail", 0) > 0)
        summary["harness_status_counts"] = dict(collections.Counter(
            str(r.get("harness_status")) for r in executed_results).most_common())
        summary["script_error_files"] = sum(1 for r in executed_results if r.get("script_errors"))
        summary["missing_support_files"] = sum(1 for r in executed_results if r.get("missing_support"))
        summary["summary_mismatch_files"] = sum(
            1 for r in executed_results if r.get("summary_mismatch"))
        # Subtests from files that timed out / crashed / never summarized are
        # a partial prefix: their unrun subtests are missing from the
        # denominator, so the all-files rate flatters. The completed-files
        # rate (summary present, clean exit) is the honest headline; the
        # partial counts stay visible separately.
        completed = [r for r in executed_results
                     if r.get("summary_present") and r.get("exit_code") == 0]
        completed_ids = {id(r) for r in completed}
        partial = [r for r in executed_results if id(r) not in completed_ids]
        cp = sum(r.get("sub_pass", 0) for r in completed)
        cf = sum(r.get("sub_fail", 0) for r in completed)
        summary["completed_files"] = len(completed)
        summary["subtests_pass_completed_files"] = cp
        summary["subtests_fail_completed_files"] = cf
        summary["subtest_pass_rate_completed_files"] = (
            round(100.0 * cp / (cp + cf), 2) if cp + cf else None)
        summary["subtests_pass_partial_files"] = sum(r.get("sub_pass", 0) for r in partial)
        summary["subtests_fail_partial_files"] = sum(r.get("sub_fail", 0) for r in partial)
        summary["transformed_script_files"] = dict(collections.Counter(
            kind for r in executed_results
            for kind in r.get("transformed_scripts", {})).most_common())
        summary["untransformed_files"] = dict(collections.Counter(
            kind for r in executed_results
            for kind in r.get("untransformed", [])).most_common())
    return summary


def file_sha256(path):
    try:
        h = hashlib.sha256()
        with open(path, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        return h.hexdigest(), os.path.getsize(path)
    except OSError:
        return None, None


def git_commit(root):
    try:
        p = subprocess.run(["git", "-C", root, "rev-parse", "HEAD"],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                           timeout=10, text=True)
        return p.stdout.strip() or None
    except (OSError, subprocess.TimeoutExpired):
        return None


def safe_run(fn, job, mode):
    """One runner-side exception must not lose the whole measurement."""
    try:
        return fn(job)
    except Exception as e:  # noqa: BLE001 - recorded as an error record
        item = job[0]
        base = {"rel": item["rel"], "category": item["category"], "status": "error",
                "reason": "runner-exception:" + type(e).__name__,
                "detail": str(e)[:300], "prelude_errors": [], "prelude_error_count": 0}
        if mode == "wpt":
            return dict(base, sub_pass=0, sub_fail=0, failures=[], missing_support=[],
                        harness_status=None, harness_message="", script_errors=[],
                        summary_present=False, summary_mismatch=False,
                        transformed_scripts={}, untransformed=[],
                        output_truncated=False)
        return [dict(base, variant="")]


def run_preflight(mode, binary, root, harness_mode, tmpdir, timeout=15.0):
    """Smoke probes that must pass before a measurement means anything.

    Catches the known engine regressions (a prelude that throws on every
    run, load/timer completion never delivering the WPT summary) in seconds
    instead of after a full run, so a broken binary's numbers are never
    mistaken for a measurement. Probes use synthetic inputs only; they do
    not touch the test data and are not counted in any rate.
    """
    probes = []

    def probe_js(name, code, expect):
        with tempfile.NamedTemporaryFile("w", suffix=".js", delete=False,
                                         encoding="utf-8", dir=tmpdir) as f:
            f.write(code)
            tmp = f.name
        try:
            rc, out, err, _ = run_process([binary, "run-js", tmp], timeout)
        finally:
            os.unlink(tmp)
        err_clean, prelude = strip_prelude_errors(err)
        ok, detail = expect(rc, out, err_clean)
        if prelude:
            ok = False
            detail = (detail + " " if detail else "") + "prelude error: " + prelude[0]
        probes.append({"name": name, "ok": ok, "exit_code": rc, "detail": detail})

    probe_js("run-js-ok", 'console.log("compat-preflight-ok");\n',
             lambda rc, out, err: (
                 rc == 0 and "compat-preflight-ok" in
                 [line.strip() for line in out.splitlines()]
                 and not thrown_error_name(err),
                 "" if rc == 0 else "exit %r" % (rc,)))
    probe_js("run-js-throw", 'throw new TypeError("compat-preflight");\n',
             lambda rc, out, err: (
                 rc not in (0, None) and thrown_error_name(err) == "TypeError",
                 "thrown=%r exit=%r" % (thrown_error_name(err), rc)))
    if mode == "wpt":
        with tempfile.TemporaryDirectory(dir=tmpdir) as td:
            page = os.path.join(td, "preflight.html")
            with open(page, "w", encoding="utf-8") as f:
                f.write(
                    '<!DOCTYPE html><html><head><title>preflight</title>'
                    '<script src="/resources/testharness.js"></script></head>'
                    '<body><script>'
                    'test(function() { assert_true(true); }, "preflight-sync");'
                    'async_test(function(t) {'
                    '  t.step_timeout(function() { t.done(); }, 0);'
                    '}, "preflight-async");'
                    "</script></body></html>")
            item = {"path": page, "rel": "preflight.html", "category": "preflight"}
            r = run_wpt_one((item, binary, root, timeout, harness_mode, tmpdir))
        ok = (r["status"] == "pass" and r["sub_pass"] == 2 and r["sub_fail"] == 0
              and r["summary_present"] and not r["prelude_error_count"])
        detail = "" if ok else (
            "status=%s reason=%s sub=%d/%d summary=%s prelude=%d" % (
                r["status"], r["reason"], r["sub_pass"], r["sub_fail"],
                r["summary_present"], r["prelude_error_count"]))
        probes.append({"name": "wpt-" + harness_mode + "-load-summary",
                       "ok": ok, "exit_code": r.get("exit_code"),
                       "detail": detail})
    return {"ok": all(p["ok"] for p in probes), "probes": probes}


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["test262", "wpt"])
    ap.add_argument("--root", required=True)
    ap.add_argument("--bin", default="zig-out/bin/illca")
    ap.add_argument("--sample", type=int, default=0)
    ap.add_argument("--seed", type=int, default=20261222)
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--timeout", type=float, default=10.0)
    ap.add_argument("--variants", choices=["both", "sloppy", "strict"], default="both")
    ap.add_argument("--wpt-harness", choices=["shim", "real"], default="shim")
    ap.add_argument("--out", default="")
    ap.add_argument("--max-failures-listed", type=int, default=50)
    ap.add_argument("--only", default="", help="only run files whose relative path contains this substring")
    ap.add_argument("--tmpdir", default="",
                    help="directory for per-test temp files (default: system temp; "
                         "point elsewhere when the system tmpfs is small or full)")
    ap.add_argument("--require-preflight", action="store_true",
                    help="abort with exit 3 (writing nothing) unless the "
                         "preflight probes pass; use for published measurements")
    ap.add_argument("--skip-preflight", action="store_true",
                    help="do not run preflight probes (recorded in the summary)")
    ap.add_argument("--resume", action="store_true",
                    help="resume from <out>.partial.jsonl checkpoint; refuses "
                         "if binary/root/selection/conditions differ")
    ap.add_argument("--no-checkpoint", action="store_true",
                    help="do not write the <out>.partial.jsonl checkpoint")
    args = ap.parse_args(argv)
    if args.jobs < 1 or args.timeout <= 0 or args.sample < 0:
        ap.error("--jobs must be >= 1, --timeout > 0, --sample >= 0")
    if args.resume and not args.out:
        ap.error("--resume requires --out")
    binary = os.path.abspath(args.bin)
    root = os.path.abspath(args.root)
    tmpdir = os.path.abspath(args.tmpdir) if args.tmpdir else None
    if tmpdir:
        os.makedirs(tmpdir, exist_ok=True)
    # Wrong paths must fail here, not produce a full run of garbage numbers.
    problems = []
    if not (os.path.isfile(binary) and os.access(binary, os.X_OK)):
        problems.append("binary not executable: " + binary)
    if not os.path.isdir(root):
        problems.append("root not a directory: " + root)
    elif args.mode == "test262":
        for sub in ("test", "harness"):
            if not os.path.isdir(os.path.join(root, sub)):
                problems.append("test262 root missing %s/: %s" % (sub, root))
        for name in ("sta.js", "assert.js"):
            if not os.path.isfile(os.path.join(root, "harness", name)):
                problems.append("test262 harness missing %s" % name)
    elif args.wpt_harness == "real":
        if not os.path.isfile(os.path.join(root, "resources", "testharness.js")):
            problems.append("wpt root missing resources/testharness.js: " + root)
    if problems:
        for p in problems:
            print("error: " + p, file=sys.stderr)
        return 2
    started_at = datetime.datetime.now(datetime.timezone.utc).isoformat()
    started_mono = time.monotonic()
    try:
        load_start = list(os.getloadavg())
    except OSError:
        load_start = None
    binary_sha_before, binary_size_before = file_sha256(binary)
    root_commit_before = git_commit(root)
    if args.skip_preflight:
        preflight = {"ok": None, "skipped": True, "probes": []}
    else:
        preflight = run_preflight(args.mode, binary, root, args.wpt_harness, tmpdir)
    if args.require_preflight and not preflight["ok"]:
        print(json.dumps({"mode": args.mode, "binary": binary,
                          "binary_sha256": binary_sha_before,
                          "binary_size": binary_size_before,
                          "root": root, "root_git_commit": root_commit_before,
                          "preflight": preflight,
                          "measurement": "not run: preflight failed"},
                         ensure_ascii=False, indent=2))
        return 3
    if args.mode == "test262":
        items, skipped = discover_test262(root)
    else:
        items, skipped = discover_wpt(root)
    discovered_before_filter = len(items)
    if args.only:
        items = [it for it in items if args.only in it["rel"]]
    selected = stratified_sample(items, args.sample, args.seed)
    selection_sha = hashlib.sha256(
        "\n".join(it["rel"] for it in selected).encode("utf-8")).hexdigest()
    fingerprint = {
        "mode": args.mode, "root": root, "root_git_commit": root_commit_before,
        "binary_sha256": binary_sha_before, "sample": args.sample,
        "seed": args.seed, "only": args.only or None,
        "timeout_seconds": args.timeout,
        "variants": args.variants if args.mode == "test262" else None,
        "wpt_harness": args.wpt_harness if args.mode == "wpt" else None,
        "selection_sha256": selection_sha,
        "selected_files": len(selected),
    }
    checkpoint_path = (args.out + ".partial.jsonl") if args.out else ""
    done_records = {}
    resumed_files = 0
    if args.resume:
        try:
            with open(checkpoint_path, encoding="utf-8") as f:
                lines = [line for line in f if line.strip()]
            header = json.loads(lines[0]) if lines else {}
            if header.get("fingerprint") != fingerprint:
                print("error: checkpoint fingerprint mismatch; refusing to mix "
                      "measurements\n  checkpoint: %s\n  current:    %s"
                      % (json.dumps(header.get("fingerprint"), sort_keys=True),
                         json.dumps(fingerprint, sort_keys=True)),
                      file=sys.stderr)
                return 2
            for line in lines[1:]:
                entry = json.loads(line)
                if entry["rel"] in done_records:
                    print("error: duplicate checkpoint entry: " + entry["rel"],
                          file=sys.stderr)
                    return 2
                done_records[entry["rel"]] = entry["records"]
        except (OSError, ValueError, KeyError) as e:
            print("error: cannot resume from %s: %s" % (checkpoint_path, e),
                  file=sys.stderr)
            return 2
        resumed_files = len(done_records)
    todo = [it for it in selected if it["rel"] not in done_records]
    if args.mode == "test262":
        jobs = [(it, binary, root, args.timeout, args.variants, tmpdir) for it in todo]
        run_one = lambda j: safe_run(run_test262_one, j, "test262")  # noqa: E731
    else:
        jobs = [(it, binary, root, args.timeout, args.wpt_harness, tmpdir) for it in todo]
        run_one = lambda j: [safe_run(run_wpt_one, j, "wpt")]  # noqa: E731
    checkpoint = None
    if checkpoint_path and not args.no_checkpoint:
        checkpoint = open(checkpoint_path, "a" if args.resume else "w",
                          encoding="utf-8")
        if not args.resume:
            checkpoint.write(json.dumps({"fingerprint": fingerprint,
                                         "started_at": started_at}) + "\n")
            checkpoint.flush()
    try:
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
            future_to_rel = {ex.submit(run_one, job): job[0]["rel"] for job in jobs}
            for fut in concurrent.futures.as_completed(future_to_rel):
                rel = future_to_rel[fut]
                records = fut.result()
                done_records[rel] = records
                if checkpoint:
                    checkpoint.write(json.dumps(
                        {"rel": rel, "records": records}, ensure_ascii=False) + "\n")
                    checkpoint.flush()
    finally:
        if checkpoint:
            checkpoint.close()
    results = [r for it in selected for r in done_records[it["rel"]]]
    results.sort(key=lambda r: (r["rel"], r.get("variant", "")))
    summary = summarize(args.mode, len(items), skipped, len(selected), results)
    binary_sha_after, binary_size_after = file_sha256(binary)
    root_commit_after = git_commit(root)
    summary["root"] = root
    summary["root_git_commit"] = root_commit_before
    summary["root_git_commit_after"] = root_commit_after
    summary["root_changed_during_run"] = root_commit_before != root_commit_after
    summary["binary"] = binary
    summary["binary_sha256"] = binary_sha_before
    summary["binary_size"] = binary_size_before
    summary["binary_sha256_after"] = binary_sha_after
    summary["binary_size_after"] = binary_size_after
    # A binary replaced mid-run (parallel rebuild) makes every number in
    # this summary unattributable; flag it instead of silently attributing
    # all results to the final binary.
    summary["binary_changed_during_run"] = binary_sha_before != binary_sha_after
    summary["preflight"] = preflight
    summary["sample"] = args.sample
    summary["seed"] = args.seed
    summary["jobs"] = args.jobs
    summary["timeout_seconds"] = args.timeout
    summary["only_filter"] = args.only or None
    summary["discovered_before_only_filter"] = discovered_before_filter
    summary["selection_sha256"] = selection_sha
    summary["resumed_files"] = resumed_files
    summary["tmpdir"] = tmpdir
    summary["started_at"] = started_at
    summary["finished_at"] = datetime.datetime.now(
        datetime.timezone.utc).isoformat()
    summary["duration_seconds"] = round(time.monotonic() - started_mono, 2)
    summary["load_average_start"] = load_start
    try:
        summary["load_average_end"] = list(os.getloadavg())
    except OSError:
        summary["load_average_end"] = None
    summary["cpu_count"] = os.cpu_count()
    summary["platform"] = platform.platform()
    if args.mode == "test262":
        summary["variants"] = args.variants
    else:
        summary["wpt_harness"] = args.wpt_harness
    failures = [r for r in results if r["status"] in ("fail", "error")][: args.max_failures_listed]
    summary["failures_sample_basis"] = "first-by-path"
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            json.dump({"summary": summary, "failures_sample": failures, "results": results},
                      f, ensure_ascii=False, indent=2)
        if checkpoint_path and os.path.exists(checkpoint_path):
            os.unlink(checkpoint_path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
