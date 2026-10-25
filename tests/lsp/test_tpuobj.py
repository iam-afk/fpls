#!/usr/bin/env python3
"""Protocol tests: object types decoded from a .TPU (WINXP.TPU) and used from source.
Run: python3 tests/lsp/run.py DIR test_tpuobj   (or this file with DIR; see test_lsp)"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lsp as T                                                      # noqa: E402
from test_lsp import Base                                                 # noqa: E402

PROG = ('program P;\nuses WinXP;\nvar d: pDeskTop;\n    w: tWindow;\nbegin\n'
        '  d^.run;\n  d^.sizex := 1;\n  w.Show;\nend.\n')




class TpuObjects(Base):
    needs_tpl = False

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        shutil.copy(os.path.join(T.D, 'WINXP.TPU'), os.path.join(cls.tp7, 'UNITS', 'WINXP.TPU'))

    def open(self, text, name='p.pas'):
        c = self.start()
        path = self.write(name, text)
        u = c.open(path, text)
        return c, u

    def test_no_diagnostics(self):
        c, u = self.open(PROG)
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        msgs = [d['message'] for d in m['params']['diagnostics']]
        self.assertEqual(msgs, [], msgs)

    def test_format_normalizes_member_case(self):
        c, u = self.open(PROG)
        out = c.formatted(u, PROG)
        self.assertIn('d^.Run;', out)
        self.assertIn('d^.SizeX', out)
        self.assertIn('w.Show;', out)

    def test_hover_and_definition_on_method(self):
        c, u = self.open(PROG)
        pos = {'line': 5, 'character': 6}
        h = c.request('textDocument/hover', {'textDocument': {'uri': u}, 'position': pos})['result']
        self.assertIsNotNone(h)
        self.assertIn('Run', str(h))
        d = c.request('textDocument/definition', {'textDocument': {'uri': u}, 'position': pos})['result']
        self.assertTrue(d)

    def test_completion_includes_inherited(self):
        c, u = self.open(PROG.replace('d^.run;', 'd^.;'))
        r = c.request('textDocument/completion', {'textDocument': {'uri': u},
                                                  'position': {'line': 5, 'character': 5}})['result']
        items = r['items'] if isinstance(r, dict) else r
        names = {i['label'] for i in items}
        self.assertTrue({'Run', 'SizeX'} <= names, sorted(names)[:40])

    def test_descendant_in_source(self):
        text = ('program P;\nuses WinXP;\ntype tMy = object(tWindow)\n  procedure Show; virtual;\nend;\n'
                'procedure tMy.Show;\nbegin\n  inherited Show;\nend;\nbegin\nend.\n')
        c, u = self.open(text)
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        self.assertEqual([d['message'] for d in m['params']['diagnostics']], [])

    def test_signature_help_names(self):
        text = 'program P;\nuses WinXP;\nvar w: tWindow;\nbegin\n  w.Init(\nend.\n'
        c, u = self.open(text)
        r = c.request('textDocument/signatureHelp', {'textDocument': {'uri': u},
                                                     'position': {'line': 4, 'character': 9}})['result']
        self.assertTrue(r and r['signatures'])
        self.assertNotIn('P1', r['signatures'][0]['label'])


class Dependencies(Base):
    """VIEWS.TPU uses OBJECTS.TPU (TPoint, TRect) and DRIVERS.TPU (not supplied: must not break the unit)."""
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        for n in ('VIEWS.TPU', 'OBJECTS.TPU'):
            src = T.borland(n)
            if src:
                shutil.copy(src, os.path.join(cls.tp7, 'UNITS', n))

    def test_unit_found_and_types_from_objects_resolved(self):
        if not os.path.exists(os.path.join(self.tp7, 'UNITS', 'VIEWS.TPU')):
            self.skipTest('VIEWS.TPU / OBJECTS.TPU are neither in DIR nor in FPLS_TP7')
        text = 'program P;\nuses Views;\nvar v: PView;\nbegin\n  v^.Origin.X := 1;\nend.\n'
        c = self.start()
        path = self.write('p.pas', text)
        u = c.open(path, text)
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        self.assertEqual([d['message'] for d in m['params']['diagnostics']], [])


if __name__ == '__main__':
    unittest.main()
