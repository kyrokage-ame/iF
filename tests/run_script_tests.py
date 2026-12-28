#!/usr/bin/env python3
import collections
import http.server
import pathlib
import subprocess
import sys
import tempfile
import threading

ROOT = pathlib.Path(__file__).resolve().parent.parent
BIN = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "zig-out" / "bin" / "illca"

failures = []
checks = 0


def check(name, cond, detail=""):
    global checks
    checks += 1
    if cond:
        print(f"PASS {name}")
    else:
        failures.append(name)
        print(f"FAIL {name} {detail}")


def make_routes(base):
    return {
        "/index.html": f"""<!doctype html><html><head><title>Before</title>
<script type="importmap">{{"imports":{{"lib":"./js/lib.js","pkg/":"./js/pkg/"}}}}</script>
</head><body><div id="out">initial</div>
<script>window.__order=['inline1'];window.__modCount=0;document.getElementById('out').textContent='inline';
import('./js/dyn.js').then(function(m){{console.log('DYN:'+m.v);}});</script>
<script src="js/ext.js"></script>
<script defer src="/js/defer.js"></script>
<script async src="js/async.js"></script>
<script>window.__order.push('inline2');</script>
<script src="js/missing.js"></script>
<script type="module">
import {{v}} from './js/mod.js';
import def from '/js/def.js';
import {{v as v2}} from '{base}/js/mod.js';
import lib from 'lib';
import {{u}} from 'pkg/util.js';
window.__order.push('module:'+v+def+v2+lib+u+':count='+window.__modCount);
document.getElementById('out').textContent='MODULE-DOM';
document.title='ScriptTestTitle';
document.addEventListener('DOMContentLoaded',function(){{window.__order.push('dcl');console.log('ORDER:'+window.__order.join(','));}});
</script>
<script type="module" src="a/main.js"></script>
<script type="module" src="b/main.js"></script>
<script type="module">import {{x}} from './js/nope.js';window.__order.push('bad-module-ran');</script>
<script nomodule>window.__order.push('nomodule-ran');</script>
<script type="text/plain">window.__order.push('plain-ran');</script>
</body></html>""",
        "/js/ext.js": "window.__order.push('ext');",
        "/js/defer.js": "window.__order.push('defer');",
        "/js/async.js": "window.__order.push('async');",
        "/js/mod.js": "window.__modCount+=1;export const v='M';console.log('META:'+import.meta.url);",
        "/js/def.js": "export default 'D';",
        "/js/lib.js": "export default 'L';",
        "/js/pkg/util.js": "export const u='U';",
        "/js/dyn.js": "export const v='dyn-ok';",
        "/a/main.js": "import {v} from './util.js';window.__order.push('a:'+v);",
        "/a/util.js": "export const v='A';",
        "/b/main.js": "import {v} from './util.js';window.__order.push('b:'+v);",
        "/b/util.js": "export const v='B';",
    }


def run_http():
    counts = collections.Counter()
    holder = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            path = self.path.split("?")[0]
            counts[path] += 1
            body = holder["routes"].get(path)
            if body is None:
                self.send_response(404)
                self.end_headers()
                self.wfile.write(b"not found")
                return
            data = body.encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/html" if path.endswith(".html") else "text/javascript")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    port = server.server_address[1]
    base = f"http://127.0.0.1:{port}"
    holder["routes"] = make_routes(base)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        with tempfile.TemporaryDirectory() as tmp:
            out = pathlib.Path(tmp) / "out.ppm"
            proc = subprocess.run(
                [str(BIN), "render", "--url", base + "/index.html", "--run-scripts",
                 "--dump-items", "--out", str(out)],
                capture_output=True, text=True, timeout=120)
    finally:
        server.shutdown()
    print("--- http stdout ---")
    print(proc.stdout)
    print("--- http stderr ---")
    print(proc.stderr)
    print("--- http request counts ---")
    for path in sorted(counts):
        print(path, counts[path])
    check("http exit 0", proc.returncode == 0, f"rc={proc.returncode}")
    check("http order", "ORDER:inline1,ext,inline2,async,defer,module:MDMLU:count=1,a:A,b:B,dcl" in proc.stdout)
    check("http dynamic import", "DYN:dyn-ok" in proc.stdout)
    check("http import.meta.url", f"META:{base}/js/mod.js" in proc.stdout)
    check("http module fetched once", counts["/js/mod.js"] == 1, f"count={counts['/js/mod.js']}")
    check("http same relative spec different dirs", counts["/a/util.js"] == 1 and counts["/b/util.js"] == 1)
    check("http dom mutated", "text=MODULE-" in proc.stdout and "text=DOM" in proc.stdout)
    check("http title mutated", "title: ScriptTestTitle" in proc.stdout)
    check("http missing classic reported", "missing.js" in proc.stderr and "status 404" in proc.stderr)
    check("http missing module reported", "nope.js" in proc.stderr)
    check("http nomodule/plain/bad-module skipped",
          "nomodule-ran" not in proc.stdout and "plain-ran" not in proc.stdout
          and "bad-module-ran" not in proc.stdout)
    check("http stats", "scripts run:" in proc.stdout and "external scripts:" in proc.stdout)


def run_file():
    with tempfile.TemporaryDirectory() as tmp:
        root = pathlib.Path(tmp)
        (root / "js").mkdir()
        (root / "js" / "ext.js").write_text(
            "window.__order.push('file-ext');document.getElementById('out').textContent='FILE-EXT';")
        (root / "js" / "mod.js").write_text("export const v='file-mod';")
        (root / "index.html").write_text("""<!doctype html><html><head><title>FileBefore</title></head>
<body><div id="out">initial</div>
<script>window.__order=['file-inline'];</script>
<script src="js/ext.js"></script>
<script type="module">import {v} from './js/mod.js';window.__order.push(v);
document.getElementById('out').textContent='FILE-MODULE-DOM';document.title='FileScriptTitle';
console.log('FILE-ORDER:'+window.__order.join(','));</script>
<script src="data:text/javascript,window.__order.push('data-classic')"></script>
</body></html>""")
        proc = subprocess.run(
            [str(BIN), "render", str(root / "index.html"), "--run-scripts",
             "--dump-items", "--out", str(root / "out.ppm")],
            capture_output=True, text=True, timeout=120)
    print("--- file stdout ---")
    print(proc.stdout)
    print("--- file stderr ---")
    print(proc.stderr)
    check("file exit 0", proc.returncode == 0, f"rc={proc.returncode}")
    check("file order", "FILE-ORDER:file-inline,file-ext,data-classic,file-mod" in proc.stdout)
    check("file dom mutated", "text=FILE-" in proc.stdout and "text=MODULE-" in proc.stdout)
    check("file title mutated", "title: FileScriptTitle" in proc.stdout)


def main():
    if not BIN.exists():
        print(f"binary not found: {BIN}")
        return 2
    run_http()
    run_file()
    print(f"checks: {checks}, failures: {len(failures)}")
    if failures:
        print("failed:", ", ".join(failures))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
