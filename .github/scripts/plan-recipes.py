#!/usr/bin/env python3
"""Which library recipes a CI run builds (slice2 PLAN.md D129, D115).

For every recipe of pixi.toml's build-libs list (dependency order) and
each of its subdirs, render the recipe (rattler-build --render-only: the
file name, which holds the variant hash and the build number) and look the
file up on universe:

  new          not on universe: build it
  same recipe  on universe, and its info/recipe/ (minus rendered_recipe.yaml
               and variant_config.yaml) and its test files are the repo's:
               skip it
  DIFFERS      on universe with other recipe or test files: an error, bump
               build.number (R15; the publish job's D96 check, moved to the
               start of the run)

A recipe's subdirs: all six (win-64, win-arm64, linux-64, linux-aarch64,
osx-64, osx-arm64), except a recipe whose test still runs the frozen
tests/pkgtest.zig (slice7 D177, D179), which is Windows only (today
zig-libgnurx), a recipe whose build.skip is `win` (slice12 D426),
which is linux and macOS only (zig-unixodbc, zig-mpich; rattler-build
renders it as no output for a Windows subdir), a recipe whose build.skip
is `not win` and whose test runs pkgtest2.zig (slice13 MPI-D9), which is
Windows only (zig-msmpi), and a recipe whose build.skip is `not linux`
(slice13 SMALL-D8), which is linux only (zig-libapparmor). Until slice10 D304 a recipe
counted as ported only when its tests ran pkgtest2.zig, which left
zig-cmake (a program, no .pc, its own test) on Windows only. A recipe is
built for all its subdirs when any needs it (one build number per
package across subdirs, D17). --force names recipes to build anyway
(their D96 state is still checked), --full builds every recipe. Dependents
of a rebuilt recipe are not rebuilt (D129): static archives do not embed
their dependencies, and a variant pin they use changes their hash.

Prints a table, appends it to $GITHUB_STEP_SUMMARY when set, and writes
to $GITHUB_OUTPUT when set: `recipes=<space-separated, in build order>`
(the selected recipes built for Windows: the Windows legs build them),
`recipes_unix=` (the selected ones built for linux and macOS: those legs
build them), `any=true|false` (any recipe selected), `win=true|false`
(any in recipes), `unix=true|false` (any in recipes_unix), and
`subdirs=<JSON list>` (the cross and test legs: every subdir some
selected recipe is built for; the Windows pair when win, the four
linux/macOS subdirs when unix, unless only linux-only recipes are
selected, SMALL-D8). Also
`legs_a=`/`legs_b=` (JSON objects, subdir -> space-separated recipes):
the selected recipes built for that subdir, split in two by estimated
build minutes (MINUTES; slice7 D217), for the cross-a job and the cross
job after it, so a leg fits the job time limit. One list per subdir, so
a leg never gets a recipe its subdir skips (a macOS leg and the linux-only
zig-libapparmor: no build, no ZIG_BIN line, which-zig fails; slice13
SMALL-D12), and a map lookup, so an empty part stays empty (an
`a && x || y` expression falls through to y when x is empty). Exit 1 on a DIFFERS row, an unknown --force name,
a universe error or a build.sh without the ZIG_BIN line. Run it from the repo root; it calls
`pixi run --locked rattler-build`.
"""
import argparse
import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import tomllib
import urllib.error
import urllib.request
import zipfile

WIN = ["win-64", "win-arm64"]
# Minutes per recipe on a win-64 cross leg (build plus its tests on 4
# cores; run 47698827527, slice7 S7-F48), for splitting a leg's recipes
# into two jobs (D217). Unlisted recipes count DEFAULT_MINUTES; icu, glib,
# libsodium and poppler are scaled from other runs or estimated. Slice 13
# (omega builds plus tests): quantlib estimated from its 10 to 13 minute
# builds on 5 cores (950 C++ objects; QUANTLIB-F9); opencv 10 to 14
# minutes on 6 CPUs, about 21 on a 4-core leg (OPENCV-D19); ffmpeg and
# lame from their win-64 builds on 5 cores (648 s, 258 s; FFMPEG-F17);
# mpich (linux and macOS only) 514-572 s on 4 CPUs (MPI-F17); flint about
# 10 minutes on 3 cores (FLINT-D8); suitesparse 340 s on 4 cores
# (SUITESPARSE-D8).
MINUTES = {
    "zig-quantlib": 25,
    "zig-gdal": 21, "zig-libsodium": 19, "zig-arrow": 17, "zig-opencv": 20,
    "zig-ffmpeg": 14, "zig-icu": 12, "zig-protobuf": 10, "zig-poppler": 10,
    "zig-mpich": 9, "zig-openssl": 8, "zig-geos": 8, "zig-flint": 8,
    "zig-proj": 6, "zig-libwebp": 6, "zig-glib": 6, "zig-suitesparse": 6,
    "zig-abseil": 5, "zig-gmp": 5, "zig-libpq": 5, "zig-libtiff": 5,
    "zig-harfbuzz": 5, "zig-hdf5": 5, "zig-libunistring": 5,
    "zig-thrift": 5, "zig-lame": 5, "zig-sqlite": 2, "zig-bzip2": 1,
}
DEFAULT_MINUTES = 4
UNIX = ["linux-64", "linux-aarch64", "osx-64", "osx-arm64"]
LINUX = ["linux-64", "linux-aarch64"]
# the files rattler-build writes into info/recipe/ itself (build paths,
# timestamps, the runner's virtual packages; the variant is in the hash)
GENERATED = {"rendered_recipe.yaml", "variant_config.yaml"}
# where the recipes' `source: path: ../../tests` lands in a package: one
# numbered dir per test entry (zig-libtiff has two since slice5 D155; a
# test after the first was missed while only 0/ was read)
TEST_FILES = re.compile(r"etc/conda/test-files/(?P<name>[^/]+)/[0-9]+/zig-libs-tests/")


# build.skip with the one condition `win` (slice12 D426), `not win`
# (slice13 MPI-D9) or `not linux` (slice13 SMALL-D8)
SKIP_WIN = re.compile(r"^ *skip:\n *- win *$", re.M)
SKIP_NOT_WIN = re.compile(r"^ *skip:\n *- not win *$", re.M)
SKIP_NOT_LINUX = re.compile(r"^ *skip:\n *- not linux *$", re.M)


def recipe_subdirs(recipe):
    """The subdirs a recipe is built for: Windows only when its test runs
    the frozen pkgtest.zig (slice7 D177, D179; slice10 D304) or its
    build.skip is `not win` (slice13 MPI-D9), linux and macOS only when its
    build.skip is `win` (slice12 D426), linux only when it is `not linux`
    (slice13 SMALL-D8), else all six."""
    with open(os.path.join("recipes", recipe, "recipe.yaml")) as f:
        text = f.read()
    if "zig-libs-tests/pkgtest.zig" in text or SKIP_NOT_WIN.search(text):
        return WIN
    if SKIP_WIN.search(text):
        return UNIX
    if SKIP_NOT_LINUX.search(text):
        return LINUX
    return WIN + UNIX


def build_order():
    with open("pixi.toml", "rb") as f:
        deps = tomllib.load(f)["tasks"]["build-libs"]["depends-on"]
    return [d["args"][0] for d in deps]


def render(recipe, subdir, universe):
    out = subprocess.run(
        ["pixi", "run", "--locked", "rattler-build", "build", "--render-only",
         "--recipe", f"recipes/{recipe}", "--target-platform", subdir,
         "-m", "variants.yaml", "-c", universe, "-c", "conda-forge"],
        check=True, capture_output=True, text=True).stdout
    names = []
    for o in json.loads(out):
        p, b = o["recipe"]["package"], o["recipe"]["build"]
        names.append(f'{p["name"]}-{p["version"]}-{b["string"]}.conda')
    if len(names) != 1:
        sys.exit(f"{recipe} {subdir}: expected one output, rendered {names}")
    return names[0]


def fetch(url):
    """The file's bytes, or None for a 404 (not published)."""
    req = urllib.request.Request(url, headers={"User-Agent": "libs-zig-pixi-ci"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            # a published file answers 303 to the CDN; a 404 after that
            # redirect is a CDN error, not "new" (the D96 step's rule)
            if e.code == 404 and e.url == url:
                return None
            err = e
        except (urllib.error.URLError, TimeoutError) as e:
            err = e
    raise RuntimeError(f"{url}: {err}")


def published_files(conda, name):
    """{info/recipe/<rel>: sha256, test/<rel>: sha256} of a published package."""
    z = zipfile.ZipFile(io.BytesIO(conda))
    info = next(n for n in z.namelist() if n.startswith("info-"))
    # tarfile has no zstd before Python 3.14: the system tar
    with tempfile.TemporaryDirectory() as d:
        subprocess.run(["tar", "--zstd", "-xf", "-", "-C", d, "info/recipe", "info/paths.json"],
                       input=z.read(info), check=True)
        files = {}
        root = os.path.join(d, "info", "recipe")
        for dirpath, _, fns in os.walk(root):
            for fn in fns:
                rel = os.path.relpath(os.path.join(dirpath, fn), root).replace(os.sep, "/")
                if rel not in GENERATED:
                    files["recipe/" + rel] = sha256(os.path.join(dirpath, fn))
        with open(os.path.join(d, "info", "paths.json")) as f:
            for p in json.load(f)["paths"]:
                m = TEST_FILES.match(p["_path"])
                if m and m["name"] == name:
                    files["tests/" + p["_path"][m.end():]] = p.get("sha256")
    return files


def repo_files(recipe, published):
    """The same keys from the repo: every file of recipes/<recipe>/, and the
    tests/ files the published package carries."""
    files = {}
    root = os.path.join("recipes", recipe)
    for dirpath, _, fns in os.walk(root):
        for fn in fns:
            rel = os.path.relpath(os.path.join(dirpath, fn), root).replace(os.sep, "/")
            files["recipe/" + rel] = sha256(os.path.join(dirpath, fn))
    for k in published:
        if k.startswith("tests/"):
            path = os.path.join("tests", k[len("tests/"):])
            files[k] = sha256(path) if os.path.exists(path) else None
    return files


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def split(recipes):
    """Two parts of a build-order list (D217): the shortest prefix with at
    least half the estimated minutes, then the rest. A prefix, so no
    recipe of the first part depends on one of the second."""
    total = sum(MINUTES.get(r, DEFAULT_MINUTES) for r in recipes)
    acc = 0
    for i, r in enumerate(recipes):
        acc += MINUTES.get(r, DEFAULT_MINUTES)
        if 2 * acc >= total:
            return recipes[:i + 1], recipes[i + 1:]
    return recipes, []


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--universe", default="https://repo.prefix.dev/universe")
    ap.add_argument("--force", default="", help="recipes to build anyway (space or comma separated)")
    ap.add_argument("--full", action="store_true", help="build every recipe")
    a = ap.parse_args()

    order = build_order()
    force = set(a.force.replace(",", " ").split())
    unknown = force - set(order)
    if unknown:
        sys.exit(f"--force: not in build-libs: {' '.join(sorted(unknown))}")
    # every build.sh prints the line the which-zig step reads ("<pkg>:
    # ZIG_BIN='...' zig version: ..."); without it that step fails after
    # the whole build (run 50547890290, zig-libgifski; slice11 S11-F10)
    no_line = [r for r in order if os.path.exists(f"recipes/{r}/build.sh")
               and "ZIG_BIN='" not in open(f"recipes/{r}/build.sh").read()]
    if no_line:
        sys.exit("build.sh without the ZIG_BIN line (which-zig): " + " ".join(no_line))

    rows, selected, build, build_unix, bad = [], [], [], [], False
    planned, leg = set(), {}
    for recipe in order:
        states = []
        sds = recipe_subdirs(recipe)
        for sd in sds:
            fn = render(recipe, sd, a.universe)
            try:
                conda = fetch(f"{a.universe}/{sd}/{fn}")
            except RuntimeError as e:
                state, bad = f"ERROR ({e})", True
            else:
                if conda is None:
                    state = "new"
                else:
                    name = fn.rsplit("-", 2)[0]
                    pub = published_files(conda, name)
                    rep = repo_files(recipe, pub)
                    diff = sorted(k for k in pub.keys() | rep.keys() if pub.get(k) != rep.get(k))
                    if diff:
                        state, bad = "DIFFERS: " + " ".join(diff) + " (bump build.number, R15)", True
                    else:
                        state = "same recipe"
            states.append(state)
            rows.append((recipe, sd, fn, state))
        if a.full or recipe in force or any(s != "same recipe" for s in states):
            selected.append(recipe)
            planned.update(sds)
            for sd in sds:
                leg.setdefault(sd, []).append(recipe)
            if any(sd in WIN for sd in sds):
                build.append(recipe)
            if any(sd in UNIX for sd in sds):
                build_unix.append(recipe)

    lines = ["| recipe | subdir | file | universe |", "|---|---|---|---|"]
    lines += [f"| {r} | {sd} | `{fn}` | {s} |" for r, sd, fn, s in rows]
    why = "full" if a.full else ("forced: " + " ".join(sorted(force)) if force else "auto")
    # the subdirs some selected recipe is built for (SMALL-D8): a run that
    # selects only linux-only recipes has no macOS legs
    subdirs = [sd for sd in WIN + UNIX if sd in planned]
    parts = {sd: split(leg[sd]) for sd in subdirs}
    legs_a = {sd: " ".join(parts[sd][0]) for sd in subdirs}
    legs_b = {sd: " ".join(parts[sd][1]) for sd in subdirs}
    lines += ["", f"build ({why}): {' '.join(selected) or 'nothing'}",
              f"Windows: {' '.join(build) or 'none'}",
              f"linux and macOS: {' '.join(build_unix) or 'none'}"]
    for sd in subdirs:
        lines += [f"cross-a {sd}: {legs_a[sd] or 'none'}",
                  f"cross {sd} (after cross-a): {legs_b[sd] or 'none'}"]
    print("\n".join(lines))
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write("\n".join(lines) + "\n")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f:
            f.write(f"recipes={' '.join(build)}\nrecipes_unix={' '.join(build_unix)}\n"
                    f"legs_a={json.dumps(legs_a)}\nlegs_b={json.dumps(legs_b)}\n"
                    f"any={'true' if selected else 'false'}\nwin={'true' if build else 'false'}\n"
                    f"unix={'true' if build_unix else 'false'}\n"
                    f"subdirs={json.dumps(subdirs)}\n")
    for r, sd, fn, s in rows:
        if s.startswith(("DIFFERS", "ERROR")):
            print(f"::error::{r} {sd} {fn}: {s}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
