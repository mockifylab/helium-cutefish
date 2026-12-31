#!/usr/bin/env python3
"""Syntax-check the Cutefish sources against the real Chromium tree.

There is no Chromium build here - a full build needs the toolchain, sysroot and
hours of compile time that the sandbox does not have (see docs/ARCHITECTURE.md) -
so this runs g++ -fsyntax-only over the new files with //third_party/skia, //base
and the rest of the checkout on the include path.  Generated buildflag headers do
not exist outside a build, so mkshim.py writes a stub for each one the compiler
asks for, with the flag names read out of the buildflag_header() target that
normally produces it.

What this proves: the code parses, every Chromium and Skia symbol it names exists
with the signature used, and the templates and conversions type-check.
What it does not prove: linking, GN dependency correctness, or run-time behaviour.

Usage: syntax_check.py [file ...]      (default: all of chromium/ui/cutefish,
                                       plus chrome/browser/ui/views/toolbar/
                                       cutefish_toolbar_plate.cc)

Paths come from the repository layout (build/src, helium-chromium/chromium);
override the tree with $CUTEFISH_SRC.
"""

import os
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
SRC = Path(os.environ.get('CUTEFISH_SRC', REPO / 'build/src'))
OVERLAY = Path(os.environ.get('CUTEFISH_OVERLAY', REPO / 'helium-chromium/chromium'))
SHIM = Path(os.environ.get('CUTEFISH_SHIM', '/tmp/shim'))
MKSHIM = HERE / 'mkshim.py'
COMPAT = HERE / 'cxx23_compat.h'

MISSING = re.compile(r'fatal error: ([A-Za-z0-9_./-]+): No such file or directory')

# Chromium builds these files with -Wall -Wextra -Werror, so a helper left behind in
# an anonymous namespace is a build error (`-Wunused-function`), not a style note.
# The build of 2026-12-31 spent four and a quarter hours before it reported one, so
# this is checked here instead: g++ does not emit -Wunused-function under
# -fsyntax-only (it is a middle-end diagnostic), so the names declared for internal
# linkage are read out of the text and counted.
INTERNAL_DEF = re.compile(
    r'^\s*(?:constexpr|inline constexpr|const|static)\b[^;{}=]*?\b(\w+)\s*\('
    r'|^\s*(?:inline )?constexpr\b[^;{}=]*?\b(\w+)\s*=', re.MULTILINE)


def unused_internal_names(path: Path) -> list:
    """Names defined for internal linkage in this file and never mentioned again."""
    text = path.read_text()
    # A name the file's own header declares is external linkage: it is used from
    # elsewhere, and the definition here merely repeats the declaration.
    header = path.with_suffix('.h')
    declared = header.read_text() if header.exists() else ''
    names = {(m.group(1) or m.group(2)) for m in INTERNAL_DEF.finditer(text)}
    names.discard(None)
    return sorted(n for n in names
                  if len(re.findall(rf'\b{n}\b', text)) < 2
                  and not re.search(rf'\b{n}\b', declared))


def check_unused(path: Path) -> bool:
    dead = unused_internal_names(path)
    for name in dead:
        print(f'  WARN {path.name}: {name} is defined here and never used '
              f'(-Wunused-function/-Wunused-variable is -Werror in the build)')
    if dead:
        print(f'FAIL {path.name}: unused internal name')
        return False
    return True


def run(args):
    return subprocess.run(args, capture_output=True, text=True)


def make_shim(header: str) -> bool:
    """Write a stub for a generated header; false if it is not a buildflag one."""
    if ('buildflags' not in header and 'buildflag' not in header
            and not header.endswith(('.mojom.h', '.mojom-shared.h', '.mojom-forward.h'))):
        return False
    result = run([sys.executable, str(MKSHIM), header])
    if result.returncode != 0:
        print(f'  shim failed for {header}: {result.stderr.strip()}')
        return False
    print(f'  shim: {result.stdout.strip()}')
    return True


def compile_cmd(path: Path) -> list:
    return [
        # GCC rejects a couple of clang-isms in upstream headers (the
        # DEFINE_VIEW_BUILDER specialisations in view_factory.h and the
        # -Wchanges-meaning diagnostic); downgrade those only.
        'g++', '-fsyntax-only', '-std=c++2b', '-fpermissive', '-Wno-changes-meaning',
        '-D__linux__', '-DUSE_AURA=1', '-DUSE_OZONE=1',
        '-include', str(COMPAT),
        f'-I{SHIM}', f'-I{SRC}', f'-I{SRC / "third_party/skia"}',
        f'-I{SRC / "third_party/abseil-cpp"}',
        f'-I{SRC / "base/allocator/partition_allocator/src"}',
        f'-I{OVERLAY}', f'-I{OVERLAY.parent}',
        '-I/usr/include/dbus-1.0',
        '-I/usr/lib/x86_64-linux-gnu/dbus-1.0/include',
        str(path),
    ]


def check(path: Path) -> bool:
    cmd = compile_cmd(path)
    for _ in range(200):
        result = run(cmd)
        if result.returncode == 0:
            print(f'OK   {path.name}')
            return check_unused(path)
        missing = MISSING.search(result.stderr)
        if missing and make_shim(missing.group(1)):
            continue
        print(f'FAIL {path.name}')
        for line in result.stderr.splitlines():
            if 'error:' in line or 'note:' in line:
                print('  ' + line.replace(str(SRC) + '/', '').replace(str(OVERLAY) + '/', ''))
        return False
    print(f'FAIL {path.name}: too many missing headers (loop limit)')
    return False


def main():
    files = [Path(a) for a in sys.argv[1:]]
    if not files:
        files = sorted((OVERLAY / 'ui' / 'cutefish').glob('*.cc'))
        # The toolbar plate lives under chrome/ because //ui/cutefish must not
        # depend on //ui/views; it is still Cutefish code and still has to be
        # checked, so it is named rather than left for a hand-typed argument.
        files.append(
            OVERLAY / 'chrome' / 'browser' / 'ui' / 'views' / 'toolbar' /
            'cutefish_toolbar_plate.cc')
        # So does the colour mixer.  It is the one file that names a colour id
        # per line, and an id or a helper that does not exist in the tree is a
        # compile error that only shows up hours into a build - which is exactly
        # how a call to a nonexistent SkColorMix() survived a series validation,
        # a lint pass and a patch-format check.
        files.append(
            OVERLAY / 'chrome' / 'browser' / 'ui' / 'color' /
            'cutefish_chrome_color_mixer.cc')
    SHIM.mkdir(parents=True, exist_ok=True)
    results = [check(f) for f in files]
    ok = all(results)
    print('RESULT:', 'all files pass' if ok else 'failures above')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
