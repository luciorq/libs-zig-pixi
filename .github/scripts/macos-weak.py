#!/usr/bin/env python3
"""No weak imports in macOS archives (slice8 D240, S8-F15).

A configure or meson link test of a libc function passes against zig's
macOS libSystem stub when the stub lists the function, whatever the
deployment target. If the headers mark the function as newer than the
target (pipe2: macOS 27; strchrnul: macOS 15.4; our floor is 13.0), the
object references it as a weak import, which is NULL on older macOS, so
the code path crashes there. zig-glib (pipe2) and zig-libidn2
(strchrnul) shipped such imports until D240.

Usage: macos-weak.py <llvm-nm> <package.conda>...
For every lib*.a in each package's payload, `llvm-nm -m` lists its
symbols; a line "(undefined) weak external <name>" is a weak import. Prints
each one and exits 1 if any; stdlib only plus `zstd` on PATH.
"""
import io
import os
import subprocess
import sys
import tarfile
import tempfile
import zipfile


def archives(conda):
    """(member name, bytes) of every static archive in a .conda payload."""
    z = zipfile.ZipFile(conda)
    pkg = next(n for n in z.namelist() if n.startswith("pkg-"))
    raw = subprocess.run(["zstd", "-dc"], input=z.read(pkg), capture_output=True, check=True).stdout
    t = tarfile.open(fileobj=io.BytesIO(raw))
    for m in t.getmembers():
        if m.isfile() and m.name.endswith(".a"):
            yield m.name, t.extractfile(m).read()


def main():
    nm, packages = sys.argv[1], sys.argv[2:]
    if not packages:
        sys.exit("macos-weak.py: no packages")
    found = 0
    with tempfile.TemporaryDirectory() as d:
        for conda in packages:
            for name, data in archives(conda):
                path = os.path.join(d, "a.a")
                with open(path, "wb") as f:
                    f.write(data)
                out = subprocess.run([nm, "-m", path], capture_output=True, text=True, check=True).stdout
                weak = sorted({line.split()[-1] for line in out.splitlines() if "(undefined) weak external" in line})
                for w in weak:
                    print(f"{os.path.basename(conda)}: {name}: weak import {w}")
                found += len(weak)
    print(f"macos-weak: {len(packages)} package(s), {found} weak import(s)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
