#!/usr/bin/env python3
"""Protocol tests of responsiveness: fast typing in a large file.
Run: python3 tests/lsp/run.py DIR test_perf   (or this file with DIR; see test_lsp)"""
import os
import sys
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_lsp import Base                                              # noqa: E402


def big_source(procs=300):
    out = ['program big;', 'uses Crt;', 'type TRec = record X, Y: Integer end;']
    for i in range(procs):
        out += ['procedure P%d(A: Integer; var R: TRec);' % i, 'var I: Integer;', 'begin',
                '  for I := 1 to A do R.X := R.X + I * %d;' % i, '  GotoXY(R.X, R.Y);', 'end;', '']
    out += ['begin', 'end.', '']
    return '\r\n'.join(out)


class Typing(Base):
    def test_fast_typing_in_a_large_file_is_answered_for_the_last_version(self):
        text = big_source(400)
        c = self.start()
        u = c.open(os.path.join(self.ws, 'big.pas'), text)
        c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        start = time.time()
        n = 25
        for v in range(2, 2 + n):                                           # a keystroke every few milliseconds
            c.change(u, text.replace('begin\r\nend.', 'begin\r\n  zz%d := 1;\r\nend.' % v), v)
            c.notify('textDocument/semanticTokens/full', {})                  # (ignored: no id) keeps the queue busy
        last = 1 + n
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u and m['params']['version'] == last, timeout=60)
        self.assertIn('zz%d' % last, m['params']['diagnostics'][0]['message'])
        versions = [x['params']['version'] for x in c.seen if x.get('method') == 'textDocument/publishDiagnostics']
        self.assertLess(len(versions), n // 2, versions)                    # the intermediate versions were skipped
        self.assertLess(time.time() - start, 30)


if __name__ == '__main__':
    unittest.main(argv=[sys.argv[0]] + [a for a in sys.argv[1:] if a.startswith('-')], verbosity=2)
