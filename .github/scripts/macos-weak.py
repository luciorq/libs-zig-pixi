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
members' symbols; a line "(undefined) weak external <name>" is a weak
import. Prints each one and exits 1 if any outside ALLOWED; stdlib only
plus `zstd` on PATH.

ALLOWED (slice8 D254): exact (archive, member, symbol) entries that are
weak on purpose. oneTBB's ittnotify (x86 only) declares the dl and
pthread calls `#pragma weak` and checks them for NULL before use
(PTHREAD_SYMBOLS, DL_SYMBOLS in ittnotify_static.c); libSystem has all
of them far below the 13.0 floor. From zig-onetbb build 5 the same
object is also in libtbbmalloc.a (slice10 D315).
"""
import io
import os
import subprocess
import sys
import tarfile
import tempfile
import zipfile

ITT = "itt_notify.cpp.o"
ALLOWED = {
    (archive, ITT, s)
    # zig-onetbb build 5 compiles the same itt_notify.cpp into tbbmalloc
    # (slice10 D315)
    for archive in ("libtbb.a", "libtbbmalloc.a")
    for s in (
        "_dlclose", "_dlerror", "_dlopen", "_dlsym",
        "_pthread_mutex_destroy", "_pthread_mutex_init",
        "_pthread_mutex_lock", "_pthread_mutex_unlock",
        "_pthread_mutexattr_destroy", "_pthread_mutexattr_init",
        "_pthread_mutexattr_settype", "_pthread_self",
    )
}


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
    found = allowed = 0
    with tempfile.TemporaryDirectory() as d:
        for conda in packages:
            for name, data in archives(conda):
                path = os.path.join(d, "a.a")
                with open(path, "wb") as f:
                    f.write(data)
                out = subprocess.run([nm, "-m", "-A", path], capture_output=True, text=True, check=True).stdout
                # -A: "<archive>:<member>: <address> (undefined) weak external <name>"
                weak = set()
                for line in out.splitlines():
                    if "(undefined) weak external" not in line:
                        continue
                    head = line.split(": ", 1)[0]
                    member = head[len(path) + 1:] if head.startswith(path + ":") else head
                    weak.add((member, line.split()[-1]))
                for member, w in sorted(weak):
                    where = f"{os.path.basename(conda)}: {name}({member})"
                    if (os.path.basename(name), member, w) in ALLOWED:
                        print(f"{where}: weak import {w} (allowed, D254)")
                        allowed += 1
                    else:
                        print(f"{where}: weak import {w}")
                        found += 1
    print(f"macos-weak: {len(packages)} package(s), {found} weak import(s), {allowed} allowed")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
