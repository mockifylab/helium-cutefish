#!/usr/bin/env python3
"""Make stub generated headers so g++ -fsyntax-only can run without a build.

Chromium generates headers like base/fuzzing_buildflags.h and
services/viz/public/mojom/.../foo.mojom.h during a build, and a syntax check here
has no build to get them from.  This writes a stand-in for the header asked for:

  buildflag headers  - the flag names are read out of the buildflag_header() (or
                       pa_buildflag_header()) target that normally produces the
                       file, and defined as BUILDFLAG_INTERNAL_<name> /
                       PA_BUILDFLAG_INTERNAL_<name> with a value from OVERRIDES or 0.
  mojom headers      - the declarations are read out of the checked-in .mojom IDL
                       that the generator consumes: enums and constants are emitted
                       with their IDL values, struct/interface/union names become
                       forward declarations plus the Ptr/Request/Response aliases the
                       generator would have written.

Only useful for checking that code parses and type-checks against these names; the
values are not a real build's and the mojom message classes are not complete.
"""

import os
import re
import sys
from pathlib import Path

SRC = Path(os.environ.get('CUTEFISH_SRC',
                          Path(__file__).resolve().parents[2] / 'build/src'))
SHIM = Path(os.environ.get('CUTEFISH_SHIM', '/tmp/shim'))

# Flags that must read true for the code under test to be the code we ship.
OVERRIDES = {
    'USE_DBUS': 1,
    'USE_GTK': 1,
    'ENABLE_PRINTING': 1,
    'IS_DESKTOP_LINUX': 1,
    'HAS_64_BIT_POINTERS': 1,
    'USE_PARTITION_ALLOC': 1,
}

MOJOM_INCLUDES = [
    'mojo/public/cpp/bindings/pending_receiver.h',
    'mojo/public/cpp/bindings/pending_remote.h',
    'mojo/public/cpp/bindings/callback_helpers.h',
    'mojo/public/cpp/bindings/struct_ptr.h',
]

MOJOM_TYPES = {
    'bool': 'bool',
    'int8': 'int8_t',
    'uint8': 'uint8_t',
    'int16': 'int16_t',
    'uint16': 'uint16_t',
    'int32': 'int32_t',
    'uint32': 'uint32_t',
    'int64': 'int64_t',
    'uint64': 'uint64_t',
    'double': 'double',
    'float': 'float',
    'string': 'std::string',
}


def guard_of(name: str) -> str:
    return name.upper().replace('/', '_').replace('.', '_').replace('-', '_') + '_'


# Headers whose include prefix is not a directory of the checkout.
ALIAS_DIRS = {'partition_alloc': 'base/allocator/partition_allocator/src/partition_alloc'}


def find_flags(header: str):
    """Return (prefix, flag names) from the buildflag target that writes header."""
    parts = Path(header).parts
    for depth in range(len(parts), 0, -1):
        base_dir = SRC.joinpath(*parts[:depth - 1])
        if not base_dir.is_dir() and parts and parts[0] in ALIAS_DIRS:
            base_dir = SRC.joinpath(ALIAS_DIRS[parts[0]], *parts[1:depth - 1])
        if not base_dir.is_dir():
            continue
        for candidate in sorted(base_dir.glob('BUILD*')):
            text = candidate.read_text()
            pattern = r'([a-z_]*buildflag_header)\(\s*"[^"]*"\s*\)\s*\{(.*?)\n\}'
            for match in re.finditer(pattern, text, re.S):
                template, body = match.group(1), match.group(2)
                head = re.search(r'header\s*=\s*"([^"]*)"', body)
                if not head:
                    continue
                # header_dir overrides where the file lands; the default is the
                # directory of the BUILD file.
                hd = re.search(r'header_dir\s*=\s*"([^"]*)"', body)
                written_dir = hd.group(1) if hd else '/'.join(parts[:depth - 1])
                if written_dir + '/' + Path(head.group(1)).name != header:
                    continue
                flags = re.search(r'flags\s*=\s*\[(.*?)\]', body, re.S)
                if not flags:
                    continue
                names = re.findall(r'"([A-Za-z0-9_]+)\s*=', flags.group(1))
                if names:
                    prefix = ('PA_BUILDFLAG_INTERNAL_'
                              if template.startswith('pa_') else 'BUILDFLAG_INTERNAL_')
                    return prefix, names
    return None, None


def write_buildflag(header: str):
    prefix, names = find_flags(header)
    if names is None:
        print(f'no buildflag_header found for {header}', file=sys.stderr)
        names = []
    guard = guard_of(header)
    lines = [f'#ifndef {guard}', f'#define {guard}']
    lines += [f'#define {prefix}{name}() ({OVERRIDES.get(name, 0)})' for name in names]
    lines.append(f'#endif  // {guard}')
    (SHIM / header).parent.mkdir(parents=True, exist_ok=True)
    (SHIM / header).write_text('\n'.join(lines) + '\n')
    return len(names), names


def strip_comments(text: str) -> str:
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    return re.sub(r'//[^\n]*', '', text)


def parse_attributes(text: str) -> str:
    """Drop [Foo=Bar] / [EnableTraits] attribute lists so declarations match cleanly."""
    return re.sub(r'\[[^\]]*\]', '', text)


MOJOM_SUFFIXES = ('.mojom.h', '.mojom-shared.h', '.mojom-forward.h')


def mojom_idl(header: str) -> str:
    """Map a generated mojom header path to the .mojom IDL it comes from."""
    for suffix in MOJOM_SUFFIXES:
        if header.endswith(suffix):
            return header[: -len(suffix)] + '.mojom'
    return header[: -len('.h')] + '.mojom'


def write_mojom(header: str):
    if header.endswith(('.mojom.h', '.mojom-forward.h')):
        # The real generator's .mojom.h includes the -shared.h enums/decls and
        # adds the mojo bindings, and callers reach the enums through whichever
        # of the three headers they include; funnelling all of them through
        # -shared.h keeps the definitions in one place (no ODR clashes when a
        # translation unit pulls in more than one).
        suffix = '.mojom-forward.h' if header.endswith('.mojom-forward.h') else '.mojom.h'
        shared = header[: -len(suffix)] + '.mojom-shared.h'
        if not (SHIM / shared).exists():
            write_mojom(shared)
        guard = guard_of(header)
        out = SHIM / header
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(f'#ifndef {guard}\n#define {guard}\n#include "{shared}"\n'
                       f'#endif  // {guard}\n')
        return 0, []
    idl = SRC / mojom_idl(header)
    forward_only = header.endswith('.mojom-forward.h')
    if not idl.is_file():
        return None
    text = strip_comments(idl.read_text())
    module = re.search(r'\bmodule\s+([A-Za-z0-9_.]+)\s*;', text)
    if not module:
        return None
    namespaces = module.group(1).split('.')
    # The generator nests the module path and mojom inside it, so a module that
    # already ends in .mojom contributes that level only once.
    if namespaces[-1] != 'mojom':
        namespaces.append('mojom')
    # The generated file is <module tail>.mojom.h, so the IDL namespace may be
    # deeper than the path; emit what the generator emits either way.
    lines = [f'// Stub for {header}, generated from {idl.relative_to(SRC)} by mkshim.py.']
    lines.append(f'#ifndef {guard_of(header)}')
    lines.append(f'#define {guard_of(header)}')
    lines.append('#include <cstdint>')
    lines.append('#include <string>')
    lines.append('#include <utility>')
    lines += [f'#include "{inc}"' for inc in MOJOM_INCLUDES]
    incl_suffix = '.mojom-forward.h' if forward_only else '.mojom-shared.h'
    for imp in re.findall(r'\bimport\s+"([^"]+)"', text):
        if (SRC / imp).is_file():
            base = imp[: -len('.mojom')]
            stub = SHIM / (base + incl_suffix)
            if not stub.exists():
                write_mojom(base + incl_suffix)
            lines.append(f'#include "{base}{incl_suffix}"')
    lines.append('')
    for i, name in enumerate(namespaces):
        lines.append(f'namespace {name} {{')

    if not forward_only:
        for match in re.finditer(r'\benum\s+([A-Za-z0-9_]+)\s*\{([^}]*)\}', text):
            name, body = match.group(1), parse_attributes(match.group(2))
            values = [v.strip() for v in body.split(',') if v.strip()]
            lines.append(f'enum class {name} : int32_t {{')
            for value in values:
                label, _, num = value.partition('=')
                lines.append(f'  {label.strip().rstrip(";")} = {num.strip().rstrip(";")},'
                             if num else f'  {label.strip().rstrip(";")},')
            lines.append('};')

        for match in re.finditer(r'\bbitstruct\s+([A-Za-z0-9_]+)\s*:\s*([A-Za-z0-9_]+)\s*\{([^}]*)\}',
                                 text):
            name, base = match.group(1), MOJOM_TYPES.get(match.group(2), 'uint32_t')
            body = parse_attributes(match.group(3))
            lines.append(f'enum class {name} : {base} {{')
            for value in [v.strip() for v in body.split(';') if v.strip()]:
                label, _, num = value.partition('=')
                lines.append(f'  {label.strip()} = {num.strip() if num else "0"},')
            lines.append('};')

        for match in re.finditer(r'\bconst\s+([A-Za-z0-9_]+)\s+([A-Za-z0-9_]+)\s*=\s*([^;]+);', text):
            base, name, value = MOJOM_TYPES.get(match.group(1), 'int32_t'), match.group(2), match.group(3).strip()
            if re.fullmatch(r'[-+0-9a-fA-FxXeE.uU]+', value):
                lines.append(f'constexpr {base} {name} = {value};')

    decls = re.findall(
        r'\b(struct|interface|union|service|enum|bitstruct|const)\s+([A-Za-z0-9_]+)',
        parse_attributes(text))
    seen = set()
    for kind, name in decls:
        if kind in ('enum', 'bitstruct', 'const') or name in seen:
            continue
        seen.add(name)
        if kind == 'interface':
            lines.append(f'class {name};')
            lines.append(f'using {name}Ptr = ::mojo::PendingRemote<{name}>;')
            lines.append(f'using {name}Request = ::mojo::PendingReceiver<{name}>;')
        else:
            lines.append(f'struct {name};')
            lines.append(f'using {name}Ptr = ::mojo::StructPtr<{name}>;')
    lines.append('')
    for name in reversed(namespaces):
        lines.append('}  // namespace ' + name)
    lines.append(f'#endif  // {guard_of(header)}')
    out = SHIM / header
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text('\n'.join(lines) + '\n')
    return len(seen), [name for _, name in decls]


def main():
    header = sys.argv[1]  # e.g. base/fuzzing_buildflags.h
    if header.endswith(MOJOM_SUFFIXES):
        result = write_mojom(header)
        if result is None:
            print(f'no .mojom source for {header}', file=sys.stderr)
            return 1
        print(f'mojom stub: {header}: {result[0]} types')
        return 0
    count, names = write_buildflag(header)
    print(f'shim: {header}: {count} flags {names}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
