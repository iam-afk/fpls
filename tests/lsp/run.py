#!/usr/bin/env python3
"""The protocol test suites (tests/lsp/test_*.py): every test class drives build/fpls over stdio.

  python3 tests/lsp/run.py DATA_DIR [-k PATTERN] [--bin DIR] [MODULE...]

DATA_DIR is the folder with the samples (testdata); TURBO.TPL, GRAPH.TPU, ... come from FPLS_TP7 (see test_lsp).
MODULE: test_lsp, test_diag, ... (default: all of them).  Exit status 1 if a test fails."""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
MODULES = ['test_lsp', 'test_diag', 'test_edit', 'test_oop', 'test_stub', 'test_tpuobj', 'test_inc', 'test_index',
           'test_types', 'test_perf', 'test_objfpc']


def main(argv):
    args = argv[1:]
    bindir = None
    if '--bin' in args:
        i = args.index('--bin')
        bindir = args[i + 1]
        del args[i:i + 2]
    pattern = None
    if '-k' in args:
        i = args.index('-k')
        pattern = args[i + 1]
        del args[i:i + 2]
    if not args or not os.path.isdir(args[0]):
        print(__doc__)
        return 2
    data, mods = os.path.abspath(args[0]), args[1:] or MODULES
    sys.path.insert(0, HERE)
    sys.argv = [sys.argv[0], data]
    import test_lsp
    if bindir:
        test_lsp.SERVER = os.path.join(bindir, 'fpls')
    suite = unittest.TestSuite()
    loader = unittest.TestLoader()
    if pattern:
        loader.testNamePatterns = ['*%s*' % pattern]
    for name in mods:
        for obj in vars(__import__(name)).values():                 # not the classes imported from other suites
            if isinstance(obj, type) and issubclass(obj, unittest.TestCase) and obj.__module__ == name:
                suite.addTests(loader.loadTestsFromTestCase(obj))
    r = unittest.TextTestRunner(verbosity=1).run(suite)
    return 0 if r.wasSuccessful() else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
