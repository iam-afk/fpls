#!/usr/bin/env python3
"""Protocol tests of the type diagnostics and inlay hints.
Run: python3 tests/lsp/run.py DIR test_types   (or this file with DIR; see test_lsp)"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lsp as T                                                      # noqa: E402


class Server(T.Base):
    def diags(self, c, text, name='t.pas'):
        u = c.open(os.path.join(self.ws, name), text)
        return c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)['params']['diagnostics']

    SRC = 'program t;\nvar i: Integer; s: string;\nbegin\n  i := s;\n  if i then i := 1;\nend.\n'

    def test_type_errors_are_published_as_errors(self):
        d = self.diags(self.start(), self.SRC)
        msgs = [(x['range']['start']['line'], x['severity'], x['message']) for x in d]
        self.assertIn((3, 1, 'type mismatch: cannot assign string to Integer'), msgs)
        self.assertIn((4, 1, 'Boolean expression expected, found Integer'), msgs)

    def test_switch_off_by_option(self):
        c = self.start(init=False)
        c.initialize(self.ws, self.tp7, options={'typeDiagnostics': False})
        self.assertEqual([x for x in self.diags(c, self.SRC) if 'mismatch' in x['message'] or 'expected' in x['message']], [])

class Inlay(T.Base):
    needs_tpl = False
    SRC = ('program t;\nconst Max = 100; Ch = \'x\'; Name = \'hello\'; Big = 70000; Typed: Integer = 3;\n'
           'var w, h: Integer;\n'
           'procedure Box(Left, Top: Integer; Width: Word; const Title: string);\nbegin\nend;\n'
           'procedure Long;\nbegin\n  w := 1;\n  w := 2;\n  w := 3;\nend;\n'
           'begin\n  Box(1, 2, w, \'x\');\n  Box(w, h, 10, Name);\nend.\n')

    def hints(self, c, text=None, rng=None, name='h.pas'):
        u = c.open(os.path.join(self.ws, name), text or self.SRC)
        c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        r = c.request('textDocument/inlayHint', {'textDocument': {'uri': u}, 'range': rng or
                      {'start': {'line': 0, 'character': 0}, 'end': {'line': 100, 'character': 0}}})
        return r['result']

    def test_parameter_names_in_calls(self):
        h = self.hints(self.start())
        labels = [(x['position']['line'], x['label']) for x in h if x.get('kind') == 2]
        for line in (13, 14):
            self.assertEqual([l for ln, l in labels if ln == line], ['Left:', 'Top:', 'Width:', 'Title:'])

    def test_a_name_the_same_as_the_parameter_gets_no_hint(self):
        text = 'program t;\nvar Left, Top: Integer;\nprocedure Go(Left, Top: Integer; N: Word);\nbegin\nend;\nbegin\n  Go(Left, Top, 5);\nend.\n'
        labels = [x['label'] for x in self.hints(self.start(), text, name='same.pas') if x.get('kind') == 2]
        self.assertEqual(labels, ['N:'])

    def test_constants_show_their_type(self):
        h = self.hints(self.start())
        got = {x['position']['character']: x['label'] for x in h if x['position']['line'] == 1 and x.get('kind') == 1}
        self.assertEqual(sorted(got.values()), [': Char', ': Integer', ': Longint', ': string[5]'])

    def test_end_label_only_for_long_routines(self):
        h = self.hints(self.start(), )
        ends = [x for x in h if 'kind' not in x]
        self.assertEqual(ends, [])
        c = self.start()
        body = ''.join('  w := %d;\n' % i for i in range(30))
        text = 'program t;\nvar w: Integer;\nprocedure Big;\nbegin\n' + body + 'end;\nbegin\nend.\n'
        ends = [x for x in self.hints(c, text, name='h2.pas') if 'kind' not in x]
        self.assertEqual([x['label'] for x in ends], [' { Big }'])
        self.assertEqual(ends[0]['position']['line'], 34)

    def test_range_limits_the_answer(self):
        c = self.start()
        h = self.hints(c, rng={'start': {'line': 14, 'character': 0}, 'end': {'line': 14, 'character': 5}}, name='h3.pas')
        self.assertTrue(h and all(x['position']['line'] == 14 for x in h))

    def test_options_switch_hints_off(self):
        c = self.start(init=False)
        c.initialize(self.ws, self.tp7, options={'inlayHints': {'parameters': False, 'constants': False, 'endLabels': 0}})
        self.assertEqual(self.hints(c, name='h4.pas'), [])

    def test_capability_is_announced(self):
        r = self.start(init=False).initialize(self.ws, self.tp7)
        self.assertTrue(r['result']['capabilities']['inlayHintProvider'])


if __name__ == '__main__':
    unittest.main()
