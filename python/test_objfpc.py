#!/usr/bin/env python3
"""Protocol tests of Free Pascal ({$mode objfpc}) files in the port (build/tp7ls).
Run: python3 tools/pyproto.py DIR test_objfpc   (the prototype knows only TP7 and fails these).
The Free Pascal installation: $TP7LS_FPC, else /usr/lib/fpc/3.2.2 (tests that need it are skipped without it)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_tp7lsp import Base, uri                                         # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FPC = os.environ.get('TP7LS_FPC') or ('/usr/lib/fpc/3.2.2' if os.path.isdir('/usr/lib/fpc/3.2.2/source/rtl') else '')
UNIT = ('unit u;\n\n{$mode objfpc}{$H+}\n\ninterface\n\nuses\n  SysUtils;\n\ntype\n  TFoo = class(TObject)\n'
        '  private\n    FX: Integer;\n  public\n    property X: Integer read FX write FX;\n  end;\n\n'
        'implementation\n\n// ' + 'x' * 140 + '\n\nend.\n')


class FpcBase(Base):
    def write_utf8(self, name, text):
        path = os.path.join(self.ws, name)
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write(text)
        return path

    def diags(self, c, u):
        return c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)['params']['diagnostics']

    def errors(self, c, u):
        return [(x['range']['start']['line'], x['message']) for x in self.diags(c, u) if x['severity'] == 1]


class ObjFpcWithoutFpc(FpcBase):
    def start_plain(self):
        c = self.start(init=False)
        c.initialize(self.ws, self.tp7, options={'fpcDir': ''})
        return c

    def test_a_clean_unit_has_no_diagnostics(self):
        c = self.start_plain()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT)
        self.assertEqual(self.diags(c, u), [])

    def test_syntax_errors_are_reported(self):
        c = self.start_plain()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT.replace('    FX: Integer;', '    FX Integer;'))
        self.assertEqual(self.errors(c, u), [(12, "expected ':'")])

    def test_inactive_branches_follow_the_defines_of_fpc(self):
        c = self.start_plain()
        src = UNIT.replace('implementation\n', 'implementation\n{$IFDEF MSDOS}\nconst A = 1;\n{$ENDIF}\n'
                           '{$IFDEF FPC}\nconst B = 2;\n{$ENDIF}\n')
        u = c.open(os.path.join(self.ws, 'u.pas'), src)
        self.assertEqual([(x['range']['start']['line'], x['severity']) for x in self.diags(c, u)], [(19, 4)])

    def test_requests_answer_null(self):
        c = self.start_plain()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT)
        self.diags(c, u)
        pos = {'textDocument': {'uri': u}, 'position': {'line': 14, 'character': 14}}
        for method, params in (('textDocument/hover', pos), ('textDocument/definition', pos),
                               ('textDocument/references', dict(pos, context={'includeDeclaration': True})),
                               ('textDocument/completion', pos),
                               ('textDocument/documentSymbol', {'textDocument': {'uri': u}}),
                               ('textDocument/semanticTokens/full', {'textDocument': {'uri': u}}),
                               ('textDocument/prepareRename', pos)):
            self.assertEqual(c.request(method, params).get('result', 'missing'), None, method)
        self.assertIsNone(c.fmt(u)['result'])

    def test_tp7_files_next_to_it_work_and_do_not_see_it(self):
        self.write_utf8('u.pas', UNIT)
        c = self.start_plain()
        text = 'program a;\nvar   X: integer;\nbegin\nx := 1;\nend.\n'
        u = c.open(os.path.join(self.ws, 'a.pas'), text)
        self.assertEqual(self.diags(c, u), [])
        self.assertEqual(c.formatted(u, text), 'program a;\n\nvar\n  X: Integer;\n\nbegin\n  X := 1;\nend.\n')
        self.assertEqual(c.request('workspace/symbol', {'query': 'TFoo'})['result'], [])


@unittest.skipUnless(FPC, 'no Free Pascal 3.2.2 with sources')
class ObjFpcWithFpc(FpcBase):
    def start_fpc(self):
        c = self.start(init=False)
        c.initialize(self.ws, self.tp7, options={'fpcDir': FPC})
        return c

    def at(self, u, line, ch):
        return {'textDocument': {'uri': u}, 'position': {'line': line, 'character': ch}}

    def test_the_sources_of_the_server_have_no_errors(self):
        c = self.start_fpc()
        for name in ('tp7lex.pas', 'tp7maps.pas', 'tp7lsp.pas'):
            path = os.path.join(ROOT, 'src', name)
            with open(path, encoding='utf-8') as f:
                u = c.open(path, f.read())
            self.assertEqual(self.errors(c, u), [], name)

    def test_unknown_identifiers_are_reported_and_members_are_not_guessed(self):
        c = self.start_fpc()
        src = ('program p;\n{$mode objfpc}{$H+}\nuses Classes;\nvar L: TStringList;\nbegin\n'
               '  L := TStringList.Create;\n  L.NoSuchMember;\n  Undeclared := 1;\nend.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.assertEqual(self.errors(c, u), [(7, "unknown identifier 'Undeclared'")])

    def test_no_tp7_rules(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT)
        self.assertEqual(self.diags(c, u), [])

    def test_definition_goes_into_the_library_sources(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'u.pas'), UNIT.replace('TFoo = class(TObject)', 'TFoo = class(Exception)'))
        self.diags(c, u)
        r = c.request('textDocument/definition', self.at(u, 10, 18))['result']
        self.assertTrue(r['uri'].endswith('/rtl/objpas/sysutils/sysutilh.inc'), r)
        r = c.request('textDocument/definition', self.at(u, 14, 30))['result']
        self.assertEqual((r['uri'], r['range']['start']['line']), (u, 12))

    def test_references_and_rename_across_files(self):
        self.write_utf8('u.pas', UNIT)
        c = self.start_fpc()
        src = ('program p;\n{$mode objfpc}{$H+}\nuses u;\nvar F: TFoo;\nbegin\n  F := TFoo.Create;\n'
               '  F.X := F.X + 1;\nend.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.assertEqual(self.errors(c, u), [])
        refs = c.request('textDocument/references', dict(self.at(u, 6, 5), context={'includeDeclaration': True}))
        got = sorted((os.path.basename(x['uri']), x['range']['start']['line']) for x in refs['result'])
        self.assertEqual(got, [('p.pas', 6), ('p.pas', 6), ('u.pas', 14)])
        r = c.request('textDocument/rename', dict(self.at(u, 6, 5), newName='Value'))['result']
        changes = r.get('changes') or {x['textDocument']['uri']: x['edits'] for x in r['documentChanges']}
        self.assertEqual(sorted((os.path.basename(k), len(v)) for k, v in changes.items()), [('p.pas', 2),
                                                                                           ('u.pas', 1)])

    def test_library_names_and_result_are_not_renamed(self):
        c = self.start_fpc()
        src = ('program p;\n{$mode objfpc}{$H+}\nuses SysUtils;\nfunction F: string;\nbegin\n'
               '  Result := IntToStr(1);\nend;\nbegin\nend.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.diags(c, u)
        self.assertIn('Free Pascal library', c.request('textDocument/prepareRename', self.at(u, 5, 13))['error']
                      ['message'])
        self.assertIn('Result', c.request('textDocument/prepareRename', self.at(u, 5, 3))['error']['message'])

    def test_fpc_dir_makes_files_without_mode_free_pascal(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'p.pas'), 'program p;\nvar class_: Integer;\nbegin\n  class_ := 1;\nend.\n')
        self.assertEqual(self.diags(c, u), [])
        r = c.request('textDocument/definition', self.at(u, 3, 3))['result']
        self.assertEqual(r['range']['start']['line'], 1)
        self.assertIsNone(c.fmt(u)['result'])


if __name__ == '__main__':
    unittest.main()
