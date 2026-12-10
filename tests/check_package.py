#!/usr/bin/env python3
"""check_package.py - Is this package exactly the addon at <ref>, plus its pinned libraries?

Buffy #88. One validator for a staged folder or a ZIP, whichever packager built
it: BigWigs' (CI) or CurseForge's own (the published file). The same file
serves Buffy, Priestly, Magely and Wildly. Buffy holds the original
(tests/check_package.py); the others copy it byte for byte and never edit it.
What differs per addon is in tests/package.txt: the files the addon ships that
its TOC doesn't load, one path per line ('#' starts a comment).

    python tests/check_package.py <dir|zip> [--repo .] [--ref HEAD]
        [--version vX.Y.Z] [--extras FILE] [--lua lua5.1]

  <dir|zip>   a folder holding <Addon>/, or the ZIP.
  --repo      the addon's repository (default: the current directory).
  --ref       the commit the package was built from (default HEAD). Everything
              about the source is read there with git, never from the working
              tree: .pkgmeta (package-as, the library pins), the TOC, the
              addon's own files and tests/package.txt.
  --version   the version the TOC must carry (a tag build: the tag).
  --extras    the extras list to use when --ref predates tests/package.txt.
  --lua       a Lua 5.1 interpreter, for the repo's tests/libfiles.lua.

The libraries come from LIBGROUPBUFFS and LIBGLASS (default: the sibling
checkouts ../LibGroupBuffs and ../LibGlass), which must be at the pins --ref
names. Each library's file list is the repo's own tests/libfiles.lua at --ref,
plus its LICENSE.

Checks, all failures reported together (exit 1; 0 when the package matches):
  * the file set is exact: the TOC, every file it loads outside Libs/, the
    extras and each library's files. Nothing missing, nothing extra.
  * the TOC is the source TOC with only `## Version: @project-version@` filled
    in (with --version, exactly that), in one line ending throughout, with no
    BOM and the same final newline. BigWigs writes CRLF and CurseForge keeps LF
    (both measured, Buffy #88); neither changes another line. That one
    comparison covers load order, library order, SavedVariables scopes,
    Interface and the project ids.
  * the addon's own files equal the git blobs at --ref, and the library files
    equal the library roots. Text (.lua .xml .toc .md .txt, LICENSE) is
    compared with CRLF read as LF; anything else byte for byte.
  * a library root that is a git checkout is at the pinned commit, with its
    shipped files unmodified. Any other root gets a notice naming the pin.
  * a ZIP's layout extracts: no name twice, no directory entry with the name
    of a file, no file under another file.
  * the packaged LibGroupBuffs finds every texture it draws in the packaged
    LibGlass (tests/libfiles.lua on the unpacked pair).
"""
import argparse
import difflib
import os
import re
import subprocess
import sys
import tempfile
import zipfile
import zlib
from pathlib import Path

TOKEN = '@project-version@'
VERSION_LINE = re.compile(r'^## Version: (.*)$', re.M)
TEXT = {'.lua', '.xml', '.toc', '.md', '.txt'}
# The libraries an addon of this family embeds: folder under Libs/ ->
# (environment variable, sibling checkout).
LIBS = {
    'LibGroupBuffs-1.0': ('LIBGROUPBUFFS', 'LibGroupBuffs'),
    'LibGlass-1.0': ('LIBGLASS', 'LibGlass'),
}


def git(repo, *args, check=True):
    r = subprocess.run(['git', '-C', str(repo), *args], capture_output=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)}: {r.stderr.decode(errors='replace').strip()}")
    return r


def show(repo, ref, path):
    """A file's bytes at ref, or None if it isn't there."""
    r = git(repo, 'cat-file', 'blob', f'{ref}:{path}', check=False)
    return r.stdout if r.returncode == 0 else None


def is_text(name):
    p = Path(name)
    return p.suffix.lower() in TEXT or p.name == 'LICENSE'


def lf(data):
    return data.replace(b'\r\n', b'\n')


def same_path(a, b):
    return os.path.normcase(str(Path(a).resolve())) == os.path.normcase(str(Path(b).resolve()))


def parse_pkgmeta(data):
    """package-as, and {external path: {url, tag | commit}}. The subset of YAML
    the family's .pkgmeta files use: top-level keys, and under externals: an
    indented "<path>:" header with indented "key: value" lines."""
    addon, externals, section, current = None, {}, None, None
    for raw in data.decode('utf-8-sig').splitlines():
        line = raw.rstrip()
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        key, _, value = line.strip().partition(':')
        value = value.strip()
        if not line[0].isspace():
            section, current = key, None
            if key == 'package-as':
                addon = value
            continue
        if section != 'externals':
            continue
        if not value:
            current = key
            externals[current] = {}
        elif current is not None:
            externals[current][key] = value
    return addon, externals


def toc_entries(toc):
    """The files a TOC loads, in order, with forward slashes."""
    lines = (s.strip() for s in lf(toc).decode('utf-8-sig').split('\n'))
    return [s.replace('\\', '/') for s in lines if s and not s.startswith('#')]


def list_lines(data):
    lines = (s.split('#', 1)[0].strip() for s in lf(data).decode('utf-8-sig').split('\n'))
    return [s.replace('\\', '/') for s in lines if s]


class Result:
    def __init__(self):
        self.errors, self.notes = [], []
        self.addon = self.version = None
        self.files = 0

    def fail(self, message):
        self.errors.append(message)


def read_package(path):
    """{name: bytes}, and what makes the ZIP's layout unsafe to extract, one
    message each. A repeated name must fail: archive.read(name) returns the
    last entry, while unzip (and tests/release_files.sh) reads the first, so
    one could hide the other. Directory entries are accepted as long as no file
    has the same name: `Core/Init.lua/` next to the file `Core/Init.lua`, or a
    file under another file (`Core/Init.lua/x.lua`), can't both be extracted,
    and WowUp's install fails on it (Codex on Magely #98)."""
    path = Path(path)
    if path.is_dir():
        files = {f.relative_to(path).as_posix(): f.read_bytes() for f in sorted(path.rglob('*')) if f.is_file()}
        return files, []
    files, repeated, folders = {}, [], set()
    with zipfile.ZipFile(path) as archive:
        for info in archive.infolist():
            if info.is_dir():
                folders.add(info.filename.rstrip('/'))
            elif info.filename in files:
                repeated.append(info.filename)
            else:
                files[info.filename] = archive.read(info)
    problems = []
    if repeated:
        problems.append('the ZIP holds these names more than once: ' + ', '.join(sorted(set(repeated))))
    # Compared case-folded: Windows (and WowUp there) sees Buffy/Buffy.lua and
    # Buffy/BUFFY.LUA/ as one path (Codex on Priestly #158).
    file_keys = {f.casefold(): f for f in files}
    clash = sorted(d for d in folders if d.casefold() in file_keys)
    if clash:
        problems.append('the ZIP holds a directory entry with the name of a file: ' + ', '.join(f + '/' for f in clash))
    # A file or a directory entry under a file: extracting it would make the
    # file a directory (Codex on #106 for the directories).
    for name in sorted(set(files) | {f + '/' for f in folders}):
        parts = name.rstrip('/').split('/')
        for i in range(1, len(parts)):
            parent = file_keys.get('/'.join(parts[:i]).casefold())
            if parent is not None:
                problems.append(f'the ZIP holds {name} under the file {parent}')
                break
    return files, problems


def library_roots(repo):
    roots = {}
    for folder, (env, sibling) in LIBS.items():
        roots[folder] = Path(os.environ.get(env) or (repo.parent / sibling)).resolve()
    return roots


def library_files(result, lua, libfiles, folder, root, roots):
    if folder == 'LibGroupBuffs-1.0':
        command = [lua, libfiles, str(root), 'ship', str(roots['LibGlass-1.0'])]
    else:
        command = [lua, libfiles, '--glass', str(root), 'ship']
    try:
        r = subprocess.run(command, capture_output=True, text=True)
    except OSError as e:
        result.fail(f'{folder}: cannot run {lua}: {e}')
        return []
    if r.returncode != 0:
        result.fail(f'{folder}: tests/libfiles.lua failed on {root}: {(r.stderr or r.stdout).strip()}')
        return []
    files = [f.strip() for f in r.stdout.splitlines() if f.strip()]
    # Each library's LICENSE ships with it. Buffy's libfiles.lua lists
    # LibGroupBuffs' LICENSE; the standalones' readers don't (Codex on #88).
    if 'LICENSE' not in files:
        files.append('LICENSE')
    return files


def check_root(result, folder, root, pin, shipped):
    top = git(root, 'rev-parse', '--show-toplevel', check=False)
    if top.returncode != 0 or not same_path(top.stdout.decode().strip(), root):
        result.notes.append(f'{folder}: {root} is not a git checkout; it must be the pin {pin}')
        return
    want = git(root, 'rev-parse', '-q', '--verify', f'{pin}^{{commit}}', check=False)
    if want.returncode != 0:
        result.fail(f'{folder}: {root} has no {pin}, the pin; fetch it or point to a checkout of it')
        return
    want = want.stdout.decode().strip()
    head = git(root, 'rev-parse', 'HEAD').stdout.decode().strip()
    if head != want:
        result.fail(f'{folder}: {root} is at {head[:7]}, not the pin {pin} ({want[:7]})')
    dirty = git(root, 'status', '--porcelain', '--', *shipped).stdout.decode().strip()
    if dirty:
        result.fail(f'{folder}: {root} has local changes to shipped files: ' + '; '.join(dirty.splitlines()))


def check_toc(result, name, got, source, version):
    if got.startswith(b'\xef\xbb\xbf'):
        result.fail(f'{name}: starts with a BOM (neither packager writes one)')
        got = got[3:]
    crlf, newlines = got.count(b'\r\n'), got.count(b'\n')
    if got.count(b'\r') != crlf:
        result.fail(f'{name}: has a bare CR')
    elif crlf and crlf != newlines:
        result.fail(f'{name}: mixed line endings ({crlf} CRLF, {newlines - crlf} LF)')
    try:
        packaged = lf(got).decode('utf-8')
    except UnicodeDecodeError:
        result.fail(f'{name}: not UTF-8')
        return
    src = lf(source).decode('utf-8-sig')
    if src.count(TOKEN) != 1 or not re.search(r'^## Version: @project-version@$', src, re.M):
        result.fail(f'the source TOC must hold "## Version: {TOKEN}" as the only {TOKEN}')
        return
    if version is None:
        m = VERSION_LINE.search(packaged)
        version = m.group(1) if m else ''
        if not version or version == TOKEN or re.search(r'\s', version):
            result.fail(f'{name}: the version was not filled in ({version!r})')
            return
    result.version = version
    want = src.replace(TOKEN, version)
    if packaged != want:
        diff = list(difflib.unified_diff(want.split('\n'), packaged.split('\n'), 'expected', 'packaged',
                                         lineterm='', n=0))
        shown = '\n'.join('      ' + line for line in diff[2:14])
        more = '\n      ...' if len(diff) > 14 else ''
        result.fail(f'{name}: differs from the source TOC with only the version filled in\n{shown}{more}')


def packaged_textures(result, lua, libfiles, addon, actual, expected):
    """LibGroupBuffs draws LibGlass's textures, which the pin check finds in
    the LibGlass checkout. The ZIP's LibGlass files are LibGlass's own ship
    list, though, so a texture a later pin keeps on disk but stops listing
    would pass there and be missing from the package. So the packaged pair is
    read too, as the client loads it: tests/libfiles.lua on the unpacked
    LibGroupBuffs, with the unpacked LibGlass as the one it draws from (Codex
    on Wildly #83). Only the library files the checker expects are written,
    each checked to land inside the temporary tree: a ZIP's own names are
    never trusted as paths (Codex on #106)."""
    prefix = f'{addon}/Libs/'
    if not any(n.startswith(prefix + 'LibGroupBuffs-1.0/') for n in actual):
        return
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        reader = tmp / 'libfiles.lua'
        reader.write_bytes(libfiles)
        libs = (tmp / 'Libs').resolve()
        try:
            for name in sorted(set(expected) & set(actual)):
                if not name.startswith(prefix):
                    continue
                target = (libs / name[len(prefix):]).resolve()
                if libs not in target.parents:
                    result.fail(f'{name}: would unpack outside the libraries folder')
                    return
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(actual[name])
        except OSError as e:
            result.fail(f'cannot unpack the libraries to check their textures: {e}')
            return
        command = [lua, str(reader), str(libs / 'LibGroupBuffs-1.0'), 'load', str(libs / 'LibGlass-1.0')]
        try:
            r = subprocess.run(command, capture_output=True, text=True)
        except OSError as e:
            result.fail(f'cannot run {lua}: {e}')
            return
        if r.returncode != 0:
            message = (r.stderr or r.stdout).strip().replace(str(libs), prefix.rstrip('/')).replace('\\', '/')
            result.fail(f'the packaged libraries: {message}')


def check(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n', 1)[0])
    parser.add_argument('package', type=Path)
    parser.add_argument('--repo', type=Path, default=Path('.'))
    parser.add_argument('--ref', default='HEAD')
    parser.add_argument('--version')
    parser.add_argument('--extras', type=Path)
    parser.add_argument('--lua', default='lua')
    args = parser.parse_args(argv)
    repo, ref, result = args.repo.resolve(), args.ref, Result()

    if git(repo, 'rev-parse', '-q', '--verify', f'{ref}^{{commit}}', check=False).returncode != 0:
        result.fail(f'{repo}: no commit {ref}')
        return result
    pkgmeta = show(repo, ref, '.pkgmeta')
    if pkgmeta is None:
        result.fail(f'no .pkgmeta at {ref}')
        return result
    addon, externals = parse_pkgmeta(pkgmeta)
    if not addon:
        result.fail(f'.pkgmeta at {ref} has no package-as')
        return result
    result.addon = addon
    toc_name = f'{addon}.toc'
    toc = show(repo, ref, toc_name)
    if toc is None:
        result.fail(f'no {toc_name} at {ref}')
        return result

    extras = show(repo, ref, 'tests/package.txt')
    if extras is None:
        if args.extras is None:
            result.fail(f'tests/package.txt is not at {ref}: pass --extras <file> (the list from a newer commit)')
            return result
        extras = args.extras.read_bytes()
        result.notes.append(f'extras from {args.extras} ({ref} has no tests/package.txt)')

    # name in the package -> expected bytes (own files, from git) or Path (library files).
    expected = {}
    own = [f for f in toc_entries(toc) if not f.startswith('Libs/')] + list_lines(extras)
    for f in own:
        blob = show(repo, ref, f)
        if blob is None:
            result.fail(f'{f}: listed by {toc_name} or tests/package.txt, but not at {ref}')
        else:
            expected[f'{addon}/{f}'] = blob

    libfiles = show(repo, ref, 'tests/libfiles.lua')
    if libfiles is None:
        result.fail(f'no tests/libfiles.lua at {ref}')
        return result
    roots = library_roots(repo)
    with tempfile.TemporaryDirectory() as tmp:
        reader = Path(tmp) / 'libfiles.lua'
        reader.write_bytes(libfiles)
        for path, spec in externals.items():
            folder = path.split('/')[-1]
            if not path.startswith('Libs/') or folder not in LIBS:
                result.fail(f'.pkgmeta external {path}: not a library this checker knows ({", ".join(LIBS)})')
                continue
            pin = spec.get('tag') or spec.get('commit')
            if not pin:
                result.fail(f'.pkgmeta external {path}: no tag or commit')
                continue
            root = roots[folder]
            files = library_files(result, args.lua, str(reader), folder, root, roots)
            if files:
                check_root(result, folder, root, pin, files)
            for f in files:
                expected[f'{addon}/Libs/{folder}/{f}'] = root / f

    # Every library file the TOC loads must come from a library .pkgmeta pins:
    # a TOC line whose external went missing would otherwise expect nothing.
    for entry in toc_entries(toc):
        if entry.startswith('Libs/') and f'{addon}/{entry}' not in expected:
            result.fail(f'{toc_name} loads {entry}, but no .pkgmeta external at {ref} provides it')

    try:
        actual, layout = read_package(args.package)
    except (OSError, zipfile.BadZipFile, ValueError, EOFError, zlib.error) as e:
        result.fail(f'{args.package}: unreadable: {e}')
        return result
    for problem in layout:
        result.fail(problem)
    toc_key = f'{addon}/{toc_name}'
    names = set(expected) | {toc_key}
    missing, extra = sorted(names - set(actual)), sorted(set(actual) - names)
    if missing:
        result.fail('missing from the package: ' + ', '.join(missing))
    if extra:
        result.fail('not expected in the package: ' + ', '.join(extra))
    if toc_key in actual:
        check_toc(result, toc_key, actual[toc_key], toc, args.version)
    for name, want in sorted(expected.items()):
        if name not in actual:
            continue
        if isinstance(want, Path):
            if not want.is_file():
                result.fail(f'{name}: {want} does not exist')
                continue
            want = want.read_bytes()
        got = actual[name]
        if is_text(name):
            want, got = lf(want), lf(got)
        if want != got:
            result.fail(f'{name}: bytes differ from {"the library root" if "/Libs/" in name else ref}')
    # Only on a package that passed everything above: then the staged library
    # files are the pinned ones byte for byte, and tests/libfiles.lua follows
    # only their trusted <Include>/<Script> paths. A changed XML could point it
    # outside the temporary tree (Codex on Priestly #158). A failing package
    # fails anyway.
    if not result.errors:
        packaged_textures(result, args.lua, libfiles, addon, actual, expected)
    result.files = len(actual)
    return result


def main(argv=None):
    try:
        result = check(argv)
    except RuntimeError as e:
        print(f'check_package: {e}', file=sys.stderr)
        return 2
    for note in result.notes:
        print(f'note: {note}')
    if result.errors:
        print(f'Package check FAILED ({len(result.errors)}):', file=sys.stderr)
        for error in result.errors:
            print(f'  - {error}', file=sys.stderr)
        return 1
    print(f'Package verified: {result.addon} {result.version}, {result.files} files: '
          'the TOC, own files and pinned libraries.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
