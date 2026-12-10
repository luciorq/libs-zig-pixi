#!/usr/bin/env python3
"""The library manifest of universe's zig-* packages (r-zig's unified plan
P17/P40 format; slice8 D220): one row per published library package and
subdir, newest build of each:

  subdir, package, version, build, filename, sha256, modules, libs, requires

modules: the pkg-config modules the package installs (zig-libs/<dir>/lib/
pkgconfig/*.pc); libs: its static archives (lib<name>.a, as <name>);
requires: its zig-* run dependencies. A package with neither a .pc nor an
archive (zig-toolchain, the noarch data packages) is left out and named on
stderr.

"Newest" is the highest version (compared piece by piece, numbers as
numbers), then the highest build number, then the latest timestamp. The
sha256 is universe's (repodata) and is checked against the downloaded file.
universe's full repodata.json is regenerated some minutes after an upload
and then cached for 30 minutes (slice7 S7-F50): run this at least about an
hour after a publish, and check that the rows name the new builds.

Downloads go to a cache keyed by sha256 (--cache, default
$XDG_CACHE_HOME/libs-zig-manifest), so a rerun fetches only new files.
Writes the TSV to --out (default stdout). Stdlib only, plus `tar` with
zstd support on PATH. Usage (the pixi task `manifest` writes
manifest/universe.tsv):

  python3 -I .github/scripts/manifest.py --out manifest/universe.tsv
"""
import argparse
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import urllib.request
import zipfile

SUBDIRS = ["linux-64", "linux-aarch64", "osx-64", "osx-arm64", "win-64", "win-arm64"]
PC = re.compile(r"zig-libs/[^/]+/lib/pkgconfig/([^/]+)\.pc$")
LIB = re.compile(r"zig-libs/[^/]+/lib/lib([^/]+)\.a$")
HEADER = ["subdir", "package", "version", "build", "filename", "sha256", "modules", "libs", "requires"]


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "libs-zig-pixi-manifest"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def version_key(v):
    """A sort key for conda versions as these packages use them (1.3.1,
    20250127.0, 9f, 2024.07.02): digits compare as numbers, letters as
    text, a number above a letter."""
    return [(1, int(p), "") if p.isdigit() else (0, 0, p) for p in re.findall(r"\d+|[A-Za-z]+", v)]


def newest(records):
    """{name: (filename, record)}: the newest build of each zig-* package."""
    best = {}
    for fn, rec in records.items():
        name = rec["name"]
        if not name.startswith("zig-"):
            continue
        key = (version_key(rec["version"]), rec.get("build_number", 0), rec.get("timestamp", 0))
        if name not in best or key > best[name][0]:
            best[name] = (key, fn, rec)
    return {n: (fn, rec) for n, (_, fn, rec) in best.items()}


def package_file(channel, subdir, fn, sha256, cache):
    path = os.path.join(cache, sha256 + ".conda")
    if os.path.exists(path):
        with open(path, "rb") as f:
            data = f.read()
        if hashlib.sha256(data).hexdigest() == sha256:
            return data
    data = get(f"{channel}/{subdir}/{fn}")
    got = hashlib.sha256(data).hexdigest()
    if got != sha256:
        sys.exit(f"manifest: {subdir}/{fn}: sha256 {got}, repodata says {sha256}")
    os.makedirs(cache, exist_ok=True)
    tmp = path + ".part"
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, path)
    return data


def contents(data):
    """The payload's file names (the pkg-*.tar.zst member of a .conda)."""
    z = zipfile.ZipFile(io.BytesIO(data))
    pkg = next(n for n in z.namelist() if n.startswith("pkg-"))
    out = subprocess.run(["tar", "--zstd", "-tf", "-"], input=z.read(pkg), capture_output=True, check=True).stdout
    return out.decode().splitlines()


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--channel", default="https://repo.prefix.dev/universe")
    ap.add_argument("--cache", default=os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "libs-zig-manifest"))
    ap.add_argument("--out", default="-")
    a = ap.parse_args()

    rows, skipped = [], []
    for sd in SUBDIRS:
        repodata = json.loads(get(f"{a.channel}/{sd}/repodata.json"))
        records = {**repodata.get("packages", {}), **repodata.get("packages.conda", {})}
        for name, (fn, rec) in sorted(newest(records).items()):
            names = contents(package_file(a.channel, sd, fn, rec["sha256"], a.cache))
            modules = sorted({m.group(1) for n in names if (m := PC.search(n))})
            libs = sorted({m.group(1) for n in names if (m := LIB.search(n))})
            if not modules and not libs:
                skipped.append(f"{sd}/{fn}")
                continue
            requires = sorted({d.split()[0] for d in rec.get("depends", []) if d.startswith("zig-")})
            rows.append([sd, name, rec["version"], rec["build"], fn, rec["sha256"],
                         ",".join(modules), ",".join(libs), ",".join(requires)])

    text = "\n".join("\t".join(r) for r in [HEADER] + rows) + "\n"
    if a.out == "-":
        sys.stdout.write(text)
    else:
        os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
        with open(a.out, "w") as f:
            f.write(text)
    for s in skipped:
        print(f"manifest: no .pc or archive, left out: {s}", file=sys.stderr)
    print(f"manifest: {len(rows)} rows ({', '.join(f'{sd} {sum(r[0] == sd for r in rows)}' for sd in SUBDIRS)})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
