English | [日本語](README-JP.md)

# iF v0.1a1

iF is a browser engine written from scratch in Zig only. It consists of two parts: illca and Fin.

It does not use existing browser engines or external libraries. HTML, CSS, JavaScript, rendering, networking, and everything else it needs are implemented from scratch.

This is alpha1. It is not a finished product, and it is not ready for everyday use.

## Current state

It is tested against 100 real sites and 100 feature sites. A site passes only if it opens within 5 seconds, stays within 150MB of memory, and its main content is actually visible.

- Real sites: 1/100 passing (Hacker News)
- Feature sites: 77/100 passing
- Static sites (30): 5/30 passing
- WPT: 24.49%
- test262 (sample): 93.35%

What works is sites where the main content is plain HTML flowing from the top: blog indexes, search results, and light government or OS pages.

What does not work is image-heavy sites, tables and long documents, modern CSS framework sites, and heavy sites like YouTube and Google. Layout breaks on many sites, and it is still slow and heavy on memory.

## Starting iFCM

You need Zig 0.17.1. Everything below assumes you are in the repository root. No iFCM binary is distributed, so you start it directly from the Zig source.

Show usage:

```sh
zig run -lc iF/ifcm.zig -- help
```

Show the game-style selection screen:

```sh
zig run -lc iF/ifcm.zig -- gui
```

iFCM is a tool for selecting and combining parts to build a core.

## Build

Builds also go through iFCM.

```sh
zig run -lc -j1 iF/ifcm.zig -- build --all --os linux --arch x86_64 --src src/zig --jobs 1 --out iFTester
```

## Layout

- `iF/illca/` and `iF/Fin/` are the core. Each can be built on its own.
- `iF/` contains the overall build, the glue, the iFTester mini browser for verification, iFCM, and template.zig.
- Parts can be added or removed by folder or by file.

## Tests

Site tests use a fixed list of sites. Do not swap URLs: scores
are only comparable when the same sites are measured the same way.

- `tests/sites/test-sites.yml` is the fixed list (100 real sites,
  100 feature sites, 25 external feature sites).
- `tests/sites/real-sites.txt`, `function-sites.txt`, and
  `function-external-sites.txt` are the same URLs, one per line.
- A site passes only if it opens within 5 seconds, stays within
  150MB of memory, and its main content is actually visible.
  Anything missing or unverified is a fail.

Check the setup without running any site:

```sh
python3 tests/sites/run_sites.py --check --bin ./iFTester
```

Run the 100+100 site tests (this takes a long time). Run it
serially, with nothing else heavy running, or the times are
meaningless. Results, logs, and screenshots go to `out/`, and
contact sheets are written as `out/sheet-real.png` and
`out/sheet-func.png`. Look at the sheets with your own eyes:
a pass whose screenshot does not show the main content is a
false pass.

```sh
python3 tests/sites/run_sites.py all --bin ./iFTester --out-dir out
```

Regenerate the sheets from existing results (needs Pillow):

```sh
python3 tests/sites/make_sheet.py --from-dir out
```

test262 and WPT: fetch the pinned sparse subsets and run every
discovered test in them. The fetched data is a sparse subset,
not the whole test262/WPT suites; report it that way. This
also takes a long time and must run serially.

```sh
python3 tests/compat/fetch_and_run_all.py --bin ./iFTester
python3 tests/compat/fetch_and_run_all.py --fetch-only
python3 tests/compat/fetch_and_run_all.py --check
```

`--sample N` runs only N files as a smoke check. A sampled run
is not a score.

## What still needs fixing

- Almost no real sites open. Only 1/100 passes.
- It is slow. The median real site takes 9.43 seconds. The goal is to open sites faster than Chrome does.
- It is heavy on memory. The median real site uses 197.7MB, and YouTube uses 991.2MB.
- Layout breaks on many sites, especially image-heavy sites, tables, and long documents.
- External feature sites are 0/22.
- Crashes remain. Google Maps crashes intermittently, and Gurunavi, Animate, and PlayStation exit abnormally.
- WPT is 24.49% and test262 is 93.35%. Compatibility is not there yet.
- Comparison against real Chrome has not been done yet.
- Tor, FTP, and PDF have not been verified over real connections yet.
- Linux aarch64 execution and the AppImages are not done yet.
- iFCM parallel builds, caching, and arbitrary part combinations are not proven yet.
- template.zig language bindings have not been verified by actually calling them and getting results back yet.

## License

MIT. Use it however you like.
