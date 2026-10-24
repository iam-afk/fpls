#!/usr/bin/env python3
"""Check of the Free Pascal ({$mode objfpc}) support against the compiler: what compiles must get no errors from us.

  python3 tools/fpccheck.py [--fpc CMD] [-Fu DIR]... [--mutate N] [--seed S] [--misses] FILE.pas...

Every FILE is compiled (CMD -s -FU<tmp> -Fu<dir of FILE> -Fu<DIR>...; CMD defaults to $FPC or `fpc`) and parsed by
build/tp7parse.  A file the compiler accepts must have no diagnostics of ours.  With --mutate N, N mutants of every
compiling FILE are made (a token deleted, duplicated, swapped with the next one, replaced by another token of the file,
or a ';' inserted); a mutant the compiler accepts but we report errors for is a false positive.  Mutants the compiler
rejects with a syntax error while we are silent are counted as misses (we have no semantics yet, so the other errors
of the compiler are not counted; --misses prints them).

Exit status 1 if there is a false positive or a compiling FILE has diagnostics.  --bin DIR overrides build/."""
import os
import random
import re
import shlex
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOKEN = re.compile(r"\{[^}]*\}|\(\*.*?\*\)|//[^\n]*|'(?:[^'\n]|'')*'|[A-Za-z_&][A-Za-z0-9_]*|\$[0-9A-Fa-f]+|%[01]+"
                   r"|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|:=|<=|>=|<>|\.\.|\+=|-=|\*=|/=|\*\*|\S", re.S)


def compiles(fpc, path, units, tmp):
    cmd = fpc + ['-s', '-FU' + tmp, '-FE' + tmp, '-Fu' + os.path.dirname(os.path.abspath(path))]
    cmd += ['-Fu' + u for u in units] + [path]
    p = subprocess.run(cmd, capture_output=True, text=True, errors='replace')
    out = p.stdout + p.stderr
    return p.returncode == 0, 'Syntax error' in out or 'Fatal: Syntax' in out, out


def our_diags(binary, path):
    p = subprocess.run([binary, path], capture_output=True, text=True, errors='replace')
    lines = p.stdout.splitlines()
    m = re.search(r'(\d+) diagnostics', lines[0] if lines else '')
    return (int(m.group(1)) if m else -1), lines[1:3]


def mutants(text, n, rnd):
    toks = [m for m in TOKEN.finditer(text) if not m.group().startswith(('{', '(*', '//'))]
    for _ in range(n):
        i = rnd.randrange(len(toks))
        t = toks[i]
        kind = rnd.choice(['delete', 'duplicate', 'swap', 'replace', 'semicolon'])
        if kind == 'delete':
            new = text[:t.start()] + text[t.end():]
        elif kind == 'duplicate':
            new = text[:t.end()] + ' ' + t.group() + text[t.end():]
        elif kind == 'swap' and i + 1 < len(toks):
            u = toks[i + 1]
            new = text[:t.start()] + u.group() + text[t.end():u.start()] + t.group() + text[u.end():]
        elif kind == 'semicolon':
            new = text[:t.end()] + ';' + text[t.end():]
        else:
            kind = 'replace'
            new = text[:t.start()] + rnd.choice(toks).group() + text[t.end():]
        line = text.count('\n', 0, t.start()) + 1
        yield '%s %r at line %d' % (kind, t.group(), line), new


def main(argv):
    args = argv[1:]
    fpc = shlex.split(os.environ.get('FPC', 'fpc'))
    bindir = os.path.join(ROOT, 'build')
    units, files, n, seed, show_misses = [], [], 0, 1, False
    while args:
        a = args.pop(0)
        if a == '--fpc':
            fpc = shlex.split(args.pop(0))
        elif a == '--bin':
            bindir = args.pop(0)
        elif a == '-Fu':
            units.append(os.path.abspath(args.pop(0)))
        elif a == '--mutate':
            n = int(args.pop(0))
        elif a == '--seed':
            seed = int(args.pop(0))
        elif a == '--misses':
            show_misses = True
        elif a.startswith('-'):
            print(__doc__)
            return 2
        else:
            files.append(a)
    if not files:
        print(__doc__)
        return 2
    parse = os.path.join(bindir, 'tp7parse')
    rnd = random.Random(seed)
    bad = fp = missed = tried = 0
    tmp = tempfile.mkdtemp(prefix='fpccheck_')
    try:
        for path in files:
            ok, _, out = compiles(fpc, path, units, tmp)
            if not ok:
                print('SKIP %s: the compiler rejects it\n  %s' % (path, '\n  '.join(out.splitlines()[-3:])))
                continue
            count, first = our_diags(parse, path)
            if count != 0:
                bad += 1
                print('DIAG %s: %d diagnostics\n  %s' % (path, count, '\n  '.join(first)))
            if not n:
                continue
            with open(path, encoding='utf-8', errors='surrogateescape') as f:
                text = f.read()
            mdir = tempfile.mkdtemp(dir=tmp)
            mout = os.path.join(mdir, 'out')
            os.makedirs(mout)
            mpath = os.path.join(mdir, os.path.basename(path))
            stem = os.path.splitext(os.path.basename(path))[0].lower()
            for what, new in mutants(text, n, rnd):
                with open(mpath, 'w', encoding='utf-8', errors='surrogateescape') as f:
                    f.write(new)
                for name in os.listdir(mout):
                    if os.path.splitext(name)[0].lower() == stem:
                        os.remove(os.path.join(mout, name))
                ok, syntax, out = compiles(fpc, mpath, units + [os.path.dirname(os.path.abspath(path))], mout)
                count, first = our_diags(parse, mpath)
                tried += 1
                if ok and count != 0:
                    fp += 1
                    print('FALSE POSITIVE %s: %s\n  %s' % (path, what, '\n  '.join(first)))
                elif syntax and count == 0:
                    missed += 1
                    if show_misses:
                        err = [x for x in out.splitlines() if 'Syntax error' in x][:1]
                        print('MISSED %s: %s\n  %s' % (path, what, '\n  '.join(err)))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print('%d files, %d with diagnostics; %d mutants, %d false positives, %d syntax errors missed'
          % (len(files), bad, tried, fp, missed))
    return 1 if bad or fp else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
