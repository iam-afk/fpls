#!/usr/bin/env python3
"""Protocol tests of the generated interface stubs of TPU units.
Run: python3 tests/lsp/run.py DIR test_stub   (or this file with DIR; see test_lsp)"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_lsp                                                       # noqa: E402
from test_lsp import Base, uri, uri_to_path                                        # noqa: E402


class Protocol(Base):
    SRC = ('program a;\n'
           'uses Crt, Dos, Graph;\n'
           'var Regs: Registers;\n'
           '    N: Word;\n'
           'begin\n'
           '  ClrScr;\n'
           '  GotoXY(1, 2);\n'
           '  Regs.AX := N;\n'
           '  TextColor(Red);\n'
           '  InitGraph(N, N, \'\');\n'
           '  WriteLn(Regs.AH);\n'
           'end.\n')

    def setUp(self):
        super().setUp()
        self.c = self.start()
        self.u = self.c.open(os.path.join(self.ws, 'a.pas'), self.SRC)

    def pos(self, needle, nth=0, off=0):
        return test_lsp.Definition.pos(self.SRC, needle, nth, off)

    def ask(self, method, needle, nth=0, off=0, **extra):
        params = {'textDocument': {'uri': self.u}, 'position': self.pos(needle, nth, off)}
        params.update(extra)
        return self.c.request('textDocument/' + method, params)['result']

    def stub_text(self, loc):
        with open(uri_to_path(loc['uri']), 'rb') as f:
            return f.read().decode('cp866').split('\r\n')

    def at(self, loc):
        r = loc['range']
        return self.stub_text(loc)[r['start']['line']][r['start']['character']:r['end']['character']]

    def test_definition_lands_on_the_name_in_the_stub(self):
        for needle, name in (('ClrScr', 'ClrScr'), ('GotoXY', 'GotoXY'), ('Red', 'Red'), ('Registers', 'Registers'),
                             ('InitGraph', 'InitGraph'), ('WriteLn', 'WriteLn'), ('Word', 'Word')):
            loc = self.ask('definition', needle)
            self.assertEqual(self.at(loc), name, needle)
            self.assertEqual(self.ask('declaration', needle), loc)
            self.assertTrue(loc['uri'].startswith(uri(self.stubs)))

    def test_fields_of_a_library_record(self):
        loc = self.ask('definition', 'AX :=')
        self.assertEqual(self.at(loc), 'AX')
        self.assertEqual(self.stub_text(loc)[loc['range']['start']['line']].strip(), 'AX: Word;  { @0 }')
        loc = self.ask('definition', 'AH)')
        self.assertEqual(self.stub_text(loc)[loc['range']['start']['line']].strip(), 'AH: Byte;  { @1 }')

    def test_unit_name_goes_to_the_top_of_its_stub(self):
        loc = self.ask('definition', 'Dos')
        self.assertEqual((os.path.basename(loc['uri']), self.at(loc)), ('Dos.pas', 'Dos'))
        self.assertEqual(loc['range']['start']['line'], 5)

    def test_type_definition(self):
        loc = self.ask('typeDefinition', 'Regs.AX')
        self.assertEqual(self.at(loc), 'Registers')
        loc = self.ask('typeDefinition', 'N: Word')
        self.assertEqual((os.path.basename(loc['uri']), self.at(loc)), ('System.pas', 'Word'))

    def test_hover_shows_the_declaration(self):
        h = self.ask('hover', 'GotoXY')['contents']['value']
        self.assertIn('procedure GotoXY(P1, P2: Byte)', h)
        self.assertIn('*unit Crt*', h)
        self.assertIn('placeholders', h)
        h = self.ask('hover', 'Red')['contents']['value']
        self.assertIn('const Red = 4', h)
        h = self.ask('hover', 'AX :=')['contents']['value']
        self.assertIn('AX: Word', h)
        self.assertIn('*field of Registers*', h)
        h = self.ask('hover', 'Registers')['contents']['value']
        self.assertIn('Registers = record', h)
        self.assertIn('AL: Byte', h)
        h = self.ask('hover', 'WriteLn')['contents']['value']
        self.assertIn('procedure WriteLn(', h)
        self.assertIn('built-in', h)

    def test_rename_of_a_library_name_is_still_refused(self):
        r = self.c.request('textDocument/rename', {'textDocument': {'uri': self.u}, 'position': self.pos('ClrScr'),
                                                    'newName': 'Clear'})
        self.assertIn('error', r)

    def test_an_open_stub_has_no_diagnostics_and_is_not_formatted(self):
        loc = self.ask('definition', 'WriteLn')
        p = uri_to_path(loc['uri'])
        with open(p, 'rb') as f:
            text = f.read().decode('cp866')
        u = self.c.open(p, text)
        m = self.c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        self.assertEqual(m['params']['diagnostics'], [])
        r = self.c.request('textDocument/formatting', {'textDocument': {'uri': u}, 'options': {}})
        self.assertEqual(r['result'], [])
        syms = self.c.request('textDocument/documentSymbol', {'textDocument': {'uri': u}})['result']
        self.assertTrue(syms)

    def test_inside_a_stub_names_still_lead_to_stubs(self):
        loc = self.ask('definition', 'Registers')
        p = uri_to_path(loc['uri'])
        text = self.stub_text(loc)
        u = self.c.open(p, '\r\n'.join(text))
        i = next(n for n, x in enumerate(text) if x.strip().startswith('AX: Word'))
        r = self.c.request('textDocument/definition', {'textDocument': {'uri': u},
                                                        'position': {'line': i, 'character': text[i].index('Word')}})['result']
        self.assertEqual(os.path.basename(r['uri']), 'System.pas')

    def test_references_do_not_report_stub_files(self):
        loc = self.ask('definition', 'Word')
        p = uri_to_path(loc['uri'])
        self.c.open(p, '\r\n'.join(self.stub_text(loc)))
        refs = self.ask('references', 'N: Word', 0, 3, context={'includeDeclaration': True})
        self.assertTrue(refs)
        self.assertTrue(all(not r['uri'].startswith(uri(self.stubs)) for r in refs), refs)


class TpuWithoutSource(Base):
    def test_a_tpu_unit_in_the_search_path_gets_a_stub(self):
        src = 'program a;\nuses Graph;\nvar D, M: Integer;\nbegin\n  InitGraph(D, M, \'\');\nend.\n'
        c = self.start()
        u = c.open(os.path.join(self.ws, 'a.pas'), src)
        r = c.request('textDocument/definition', {'textDocument': {'uri': u},
                                                   'position': test_lsp.Definition.pos(src, 'InitGraph')})['result']
        self.assertEqual(os.path.basename(r['uri']), 'Graph.pas')
        self.assertTrue(r['uri'].startswith(uri(self.stubs)))


if __name__ == '__main__':
    unittest.main(verbosity=2)
