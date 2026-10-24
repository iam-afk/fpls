#!/usr/bin/env python3
"""Protocol tests of Free Pascal ({$mode objfpc}) files in the port (build/tp7ls): only what is supported is answered.
Run: python3 tools/pyproto.py DIR test_objfpc   (the prototype knows only TP7 and fails these)"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_tp7lsp import Base                                             # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UNIT = ('unit u;\n\n{$mode objfpc}{$H+}\n\ninterface\n\nuses\n  SysUtils;\n\ntype\n  TFoo = class(TObject)\n'
        '  private\n    FX: Integer;\n  public\n    property X: Integer read FX write FX;\n  end;\n\n'
        'implementation\n\n// ' + 'x' * 140 + '\n\nend.\n')


class ObjFpcFiles(Base):
    def write_utf8(self, name, text):
        path = os.path.join(self.ws, name)
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text)
        return path

    def diags(self, c, u):
        return c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)['params']['diagnostics']

    def test_a_clean_unit_has_no_diagnostics(self):
        c = self.start()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT)
        self.assertEqual(self.diags(c, u), [])

    def test_the_sources_of_the_server_have_no_diagnostics(self):
        c = self.start()
        for name in ('tp7lex.pas', 'tp7maps.pas', 'tp7lsp.pas'):
            path = os.path.join(ROOT, 'src', name)
            with open(path, encoding='utf-8') as f:
                u = c.open(path, f.read())
            self.assertEqual([x for x in self.diags(c, u) if x['severity'] == 1], [], name)

    def test_syntax_errors_are_reported(self):
        c = self.start()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT.replace('    FX: Integer;', '    FX Integer;'))
        d = self.diags(c, u)
        self.assertEqual([(x['range']['start']['line'], x['message']) for x in d], [(12, "expected ':'")])

    def test_inactive_branches_follow_the_defines_of_fpc(self):
        c = self.start()
        src = UNIT.replace('implementation\n', 'implementation\n{$IFDEF MSDOS}\nconst A = 1;\n{$ENDIF}\n'
                           '{$IFDEF FPC}\nconst B = 2;\n{$ENDIF}\n')
        u = c.open(os.path.join(self.ws, 'u.pas'), src)
        d = self.diags(c, u)
        self.assertEqual([(x['range']['start']['line'], x['severity']) for x in d], [(19, 4)])

    def test_unsupported_requests_answer_null(self):
        c = self.start()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT)
        self.diags(c, u)
        pos = {'textDocument': {'uri': u}, 'position': {'line': 14, 'character': 14}}
        for method, params in (('textDocument/hover', pos), ('textDocument/definition', pos),
                               ('textDocument/references', dict(pos, context={'includeDeclaration': True})),
                               ('textDocument/completion', pos), ('textDocument/documentSymbol', {'textDocument':
                                                                                               {'uri': u}}),
                               ('textDocument/semanticTokens/full', {'textDocument': {'uri': u}}),
                               ('textDocument/inlayHint', {'textDocument': {'uri': u}, 'range': {
                                   'start': {'line': 0, 'character': 0}, 'end': {'line': 30, 'character': 0}}}),
                               ('textDocument/prepareRename', pos)):
            r = c.request(method, params)
            self.assertEqual(r.get('result', 'missing'), None, method)
        self.assertIsNone(c.fmt(u)['result'])

    def test_tp7_files_next_to_it_work_and_do_not_see_it(self):
        self.write_utf8('u.pas', UNIT)
        c = self.start()
        p = os.path.join(self.ws, 'a.pas')
        text = 'program a;\nvar   X: integer;\nbegin\nx := 1;\nend.\n'
        u = c.open(p, text)
        self.assertEqual(self.diags(c, u), [])
        self.assertEqual(c.formatted(u, text), 'program a;\n\nvar\n  X: Integer;\n\nbegin\n  X := 1;\nend.\n')
        r = c.request('workspace/symbol', {'query': 'TFoo'})['result']
        self.assertEqual(r, [])


if __name__ == '__main__':
    unittest.main()
