#!/usr/bin/env python3
"""Make a contact sheet (one PNG) from site-test results.

Input is a results JSON list as written by run_sites.py
(results-real.json / results-func.json / results-ext.json).
Each cell shows the screenshot, pass/fail, wall time, memory,
the URL, and the fail reasons, so a human can check with their
own eyes that no pass is a false pass.

Usage:
  make_sheet.py results-real.json sheet-real.png --title "Real sites 100" --total 100
  make_sheet.py --from-dir out/          # sheet-real/func/ext.png from out/run100/
Needs Pillow (pip install Pillow).
"""
import argparse
import json
import os
import sys


def _font(sz):
    from PIL import ImageFont
    for p in ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
              "/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, sz)
            except Exception:
                pass
    return ImageFont.load_default()


def sheet(results, out, title, total):
    from PIL import Image, ImageDraw
    cols, tw, th, label_h = 5, 400, 274, 104
    rows = max(1, (len(results) + cols - 1) // cols)
    im = Image.new("RGB", (cols * tw, rows * (th + label_h) + 60), "white")
    d = ImageDraw.Draw(im)
    ok = sum(1 for r in results if r.get("ok"))
    d.text((10, 10),
           f"{title}  total {total} judged {len(results)} pass {ok} "
           f"fail {len(results) - ok} unjudged {total - len(results)}",
           fill="black", font=_font(28))
    for i, r in enumerate(results):
        x, y = (i % cols) * tw, 60 + (i // cols) * (th + label_h)
        try:
            with Image.open(r.get("ppm") or "") as shot0:
                shot = shot0.convert("RGB")
            shot.thumbnail((tw - 8, th - 8))
            im.paste(shot, (x + 4, y + 4))
        except Exception:
            d.rectangle([x + 4, y + 4, x + tw - 4, y + th - 4],
                        outline="red")
            d.text((x + 12, y + 20), "NO SHOT", fill="red", font=_font(24))
        verdict = "PASS" if r.get("ok") else "FAIL"
        color = "green" if r.get("ok") else "red"
        d.rectangle([x, y + th, x + tw, y + th + label_h], outline="gray")
        d.text((x + 6, y + th + 4),
               f"{r['kind']}{r['idx']:03d} {r['name']} [{verdict}] "
               f"wall={r.get('wall')}s rss={r.get('rss_mb')}MB",
               fill=color, font=_font(17))
        d.text((x + 6, y + th + 28), str(r.get("url", ""))[:64],
               fill="black", font=_font(14))
        d.text((x + 6, y + th + 50),
               "; ".join(r.get("reasons") or [])[:90],
               fill="black", font=_font(14))
        d.text((x + 6, y + th + 72),
               f"log=run100/logs/{r['kind']}{r['idx']:03d}.log "
               f"shot={r['kind']}{r['idx']:03d}.ppm",
               fill="black", font=_font(13))
    parent = os.path.dirname(os.path.abspath(out))
    os.makedirs(parent, exist_ok=True)
    im.save(out)
    print(out, im.size, "pass", ok, "/", len(results), flush=True)
    return out


def sheets_from_dir(out_dir):
    """sheet-real/func/ext.png next to out_dir, from out_dir/run100/."""
    made = []
    for kind, title, total in (("real", "Real sites 100", 100),
                               ("func", "Feature sites 100", 100),
                               ("ext", "External feature sites 25", 25)):
        p = os.path.join(out_dir, "run100", f"results-{kind}.json")
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                made.append(sheet(json.load(f),
                                  os.path.join(out_dir, f"sheet-{kind}.png"),
                                  title, total))
        elif kind != "ext":
            print("missing", p, flush=True)
    return made


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("results", nargs="?", help="results-*.json")
    ap.add_argument("out", nargs="?", help="output PNG")
    ap.add_argument("--title", default="Sites")
    ap.add_argument("--total", type=int, default=100)
    ap.add_argument("--from-dir", default="",
                    help="make sheet-real/func/ext.png from DIR/run100/")
    a = ap.parse_args(argv)
    if a.from_dir:
        return 0 if sheets_from_dir(a.from_dir) else 2
    if not a.results or not a.out:
        ap.error("give results JSON and output PNG, or --from-dir DIR")
    with open(a.results, encoding="utf-8") as f:
        sheet(json.load(f), a.out, a.title, a.total)
    return 0


if __name__ == "__main__":
    sys.exit(main())
