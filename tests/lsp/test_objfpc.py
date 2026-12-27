#!/usr/bin/env python3
"""Protocol tests of Free Pascal ({$mode objfpc}) files in the port (build/fpls).
Run: python3 tests/lsp/run.py DIR test_objfpc   (or this file with DIR; see test_lsp).
The Free Pascal installation: $FPLS_FPC, else /usr/lib/fpc/3.2.2 or Debian's /usr/lib/x86_64-linux-gnu/fpc/3.2.2 with
/usr/share/fpcsrc/3.2.2 (tests that need it are skipped without it)."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_lsp import Base, borland                                # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FPC = os.environ.get('FPLS_FPC') or next((d for d in ('/usr/lib/fpc/3.2.2', '/usr/lib/x86_64-linux-gnu/fpc/3.2.2')
                                         if os.path.isdir(d + '/units') and (os.path.isdir(d + '/source/rtl') or
                                                                             os.path.isdir('/usr/share/fpcsrc/3.2.2/rtl'))), '')
UNIT = ('unit u;\n\n{$mode objfpc}{$H+}\n\ninterface\n\nuses\n  SysUtils;\n\ntype\n  TFoo = class(TObject)\n'
        '  private\n    FX: Integer;\n  public\n    property X: Integer read FX write FX;\n  end;\n\n'
        'implementation\n\n// ' + 'x' * 140 + '\n\nend.\n')


class FpcBase(Base):
    needs_tpl = False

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
        c.initialize(self.ws, self.tp7)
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
        if not borland('TURBO.TPL'):
            self.skipTest('TURBO.TPL is neither in DIR nor in FPLS_TP7')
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
        c.initialize(self.ws, FPC)
        return c

    def at(self, u, line, ch):
        return {'textDocument': {'uri': u}, 'position': {'line': line, 'character': ch}}

    def test_the_sources_of_the_server_have_no_errors(self):
        c = self.start_fpc()
        for name in ('fplex.pas', 'fpmaps.pas', 'fplsp.pas'):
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

    def test_definition_of_a_library_routine_is_its_body_in_another_include_file(self):
        c = self.start_fpc()
        src = 'program p;\n{$mode objfpc}{$H+}\nuses SysUtils;\nbegin\n  WriteLn(IntToHex(1, 2));\n  Halt;\nend.\n'
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.diags(c, u)
        for line, ch, method, tail, word in ((4, 12, 'definition', '/rtl/objpas/sysutils/sysstr.inc', 'IntToHex'),
                                             (4, 12, 'declaration', '/rtl/objpas/sysutils/sysstrh.inc', 'IntToHex'),
                                             (5, 2, 'definition', '/rtl/inc/system.inc', 'Halt'),
                                             (5, 2, 'declaration', '/rtl/inc/systemh.inc', 'Halt')):
            r = c.request('textDocument/' + method, self.at(u, line, ch))['result']
            r = r[0] if isinstance(r, list) else r
            self.assertTrue(r['uri'].endswith(tail), (method, word, r))
            with open(r['uri'][len('file://'):], encoding='latin-1') as f:
                text = f.read().split('\n')[r['range']['start']['line']]
            st, en = r['range']['start']['character'], r['range']['end']['character']
            self.assertEqual(text[st:en].lower(), word.lower(), (method, text))

    def test_open_library_buffer_gets_full_body_analysis(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'p.pas'), 'program p; uses SysUtils; begin end.')
        self.assertEqual(self.errors(c, u), [])
        root = os.path.join(FPC, 'source')
        if not os.path.isdir(os.path.join(root, 'rtl')):
            root = '/usr/share/fpcsrc/3.2.2'
        path = os.path.join(root, 'rtl', 'unix', 'sysutils.pp')
        src = ('unit SysUtils;\n{$mode objfpc}\ninterface\nprocedure A;\nimplementation\n'
               'procedure A;\nbegin\n  UnknownInBody;\nend;\nend.\n')
        lib = c.open(path, src)
        self.assertEqual(self.errors(c, lib), [(7, "unknown identifier 'UnknownInBody'")])

    def test_repeated_imported_overloads_use_each_calls_arguments(self):
        self.write_utf8('choices.pas', 'unit choices;\n{$mode objfpc}\ninterface\ntype TNumber = Integer;\n'
                        'procedure Pick(A, B: TNumber); overload;\nprocedure Pick(A, B: string); overload;\n'
                        'implementation\nprocedure Pick(A, B: TNumber); begin end;\n'
                        'procedure Pick(A, B: string); begin end;\nend.\n')
        c = self.start_fpc()
        src = ('program p;\n{$mode objfpc}\nuses choices;\nvar S: string;\nbegin\n'
               '  Pick(1, 2);\n  Pick(S, S);\n  Pick(3, 4);\nend.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.assertEqual(self.errors(c, u), [])
        for line, target in [(5, 4), (6, 5), (7, 4)]:
            r = c.request('textDocument/declaration', self.at(u, line, 2))['result']
            if isinstance(r, list):
                self.assertEqual(len(r), 1)
                r = r[0]
            self.assertEqual((os.path.basename(r['uri']), r['range']['start']['line']), ('choices.pas', target))

    def test_definition_picks_the_overload_by_argument_types(self):
        c = self.start_fpc()
        src = ('program p;\n{$mode objfpc}{$H+}\n'
               'procedure F(A: Integer); overload; begin end;\n'
               'procedure F(const S: string); overload; begin end;\n'
               'procedure G(A: Int64); overload; begin end;\n'
               'procedure G(A: QWord); overload; begin end;\n'
               'var S: string;\nbegin\n  F(S);\n  F(1);\n  G(1);\nend.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.diags(c, u)
        r = c.request('textDocument/definition', self.at(u, 8, 2))['result']
        r = r[0] if isinstance(r, list) else r
        self.assertEqual((r['uri'], r['range']['start']['line']), (u, 3))
        r = c.request('textDocument/definition', self.at(u, 9, 2))['result']
        r = r[0] if isinstance(r, list) else r
        self.assertEqual((r['uri'], r['range']['start']['line']), (u, 2))
        r = c.request('textDocument/definition', self.at(u, 10, 2))['result']
        self.assertEqual(sorted(x['range']['start']['line'] for x in r), [4, 5])
        h = c.request('textDocument/signatureHelp', self.at(u, 8, 4))['result']
        self.assertEqual(h['activeSignature'], 1)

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

    SRC = ('program p;\n{$mode objfpc}{$H+}\nuses SysUtils, Classes;\ntype\n  TBase = class\n  private\n'
           '    FSecret: Integer;\n  public\n    procedure Run;\n  end;\n  TFoo = class(TBase)\n  private\n'
           '    FX: Integer;\n  public\n    property X: Integer read FX write FX;\n    function Sum(A: Integer): Integer; overload;\n'
           '    function Sum(A, B: Integer): Integer; overload;\n  end;\n'
           'procedure TBase.Run; begin end;\n'
           'function TFoo.Sum(A: Integer): Integer; begin Result := A; end;\n'
           'function TFoo.Sum(A, B: Integer): Integer; begin Result := A + B; end;\n'
           'var F: TFoo; L: TStringList;\nbegin\n  F := TFoo.Create;\n  F.Run;\n  WriteLn(F.Sum(1, 2), F.X);\n'
           '  L := TStringList.Create;\n  L.Add(IntToStr(F.X));\nend.\n')

    def open_src(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'p.pas'), self.SRC)
        self.assertEqual(self.errors(c, u), [])
        return c, u

    def test_hover(self):
        c, u = self.open_src()
        hover = lambda line, ch: c.request('textDocument/hover', self.at(u, line, ch))['result']['contents']['value']
        self.assertIn('property X: Integer read FX write FX', hover(25, 25))
        self.assertIn('*property of TFoo*', hover(25, 25))
        self.assertIn('Result: Integer', hover(19, 46))
        self.assertIn('function TFoo.Sum(A, B: Integer): Integer', hover(25, 12))
        self.assertIn('function TStringList.Add(const S: string): Integer; override', hover(27, 4))
        h = hover(26, 7)
        self.assertIn('type TStringList = class(TStrings)', h)
        self.assertIn('*declared in classesh.inc', h)
        self.assertIsNone(c.request('textDocument/hover', self.at(u, 25, 17)).get('result'))

    def test_completion_after_a_dot(self):
        c, u = self.open_src()
        r = c.request('textDocument/completion', self.at(u, 24, 4))['result']
        labels = {i['label'] for i in (r['items'] if isinstance(r, dict) else r)}
        self.assertTrue({'Run', 'Sum', 'X', 'FX', 'Free', 'ClassName'} <= labels, labels)
        r = c.request('textDocument/completion', self.at(u, 27, 4))['result']
        labels = {i['label'] for i in (r['items'] if isinstance(r, dict) else r)}
        self.assertTrue({'Add', 'Sort', 'Sorted', 'Count', 'Free'} <= labels)
        self.assertNotIn('FList', labels)

    def test_signature_help_lists_overloads(self):
        c, u = self.open_src()
        r = c.request('textDocument/signatureHelp', self.at(u, 25, 18))['result']
        self.assertEqual([s['label'] for s in r['signatures']], ['function TFoo.Sum(A: Integer): Integer; overload',
                                                                  'function TFoo.Sum(A, B: Integer): Integer; overload'])
        self.assertEqual((r['activeSignature'], r['activeParameter']), (1, 1))

    def test_outline_with_conditional_before_mode_uses_its_own_default(self):
        c = self.start_fpc()
        src = ('{$ifdef FPC_OBJFPC}program Outline;{$else}program Bound;{$endif}\n'
               '{$mode objfpc}\nbegin end.\n')
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.assertEqual(self.errors(c, u), [])
        syms = c.request('textDocument/documentSymbol', {'textDocument': {'uri': u}})['result']
        self.assertEqual(syms[0]['name'], 'Outline')

    def test_document_symbols_and_type_hierarchy(self):
        c, u = self.open_src()
        syms = c.request('textDocument/documentSymbol', {'textDocument': {'uri': u}})['result']
        names = lambda xs: [x['name'] for x in xs]
        foo = [x for x in syms[0]['children'] if x['name'] == 'TFoo'][0]
        self.assertEqual((foo['kind'], foo['detail']), (5, 'class(TBase)'))
        self.assertEqual(names(foo['children']), ['FX', 'X', 'Sum', 'Sum'])
        item = c.request('textDocument/prepareTypeHierarchy', self.at(u, 10, 3))['result'][0]
        chain = [item['name']]
        while True:
            up = c.request('typeHierarchy/supertypes', {'item': item})['result']
            if not up:
                break
            item = up[0]
            chain.append(item['name'])
        self.assertEqual(chain, ['TFoo', 'TBase', 'TObject'])
        sub = c.request('typeHierarchy/subtypes', {'item': c.request('textDocument/prepareTypeHierarchy',
                                                                     self.at(u, 4, 3))['result'][0]})['result']
        self.assertEqual(names(sub), ['TFoo'])

    def test_inlay_hints_name_parameters(self):
        c, u = self.open_src()
        r = c.request('textDocument/inlayHint', {'textDocument': {'uri': u}, 'range': {
            'start': {'line': 0, 'character': 0}, 'end': {'line': 40, 'character': 0}}})['result']
        params = [(h['position']['line'], h['label']) for h in r if h.get('kind') == 2]
        self.assertEqual(params, [(25, 'A:'), (25, 'B:'), (27, 'S:'), (27, 'Value:')])

    def test_semantic_tokens(self):
        c, u = self.open_src()
        data = c.request('textDocument/semanticTokens/full', {'textDocument': {'uri': u}})['result']['data']
        self.assertTrue(len(data) > 100 and len(data) % 5 == 0)

    def test_fpc_dir_makes_files_without_mode_free_pascal(self):
        c = self.start_fpc()
        u = c.open(os.path.join(self.ws, 'p.pas'), 'program p;\nvar class_: Integer;\nbegin\n  class_ := 1;\nend.\n')
        self.assertEqual(self.diags(c, u), [])
        r = c.request('textDocument/definition', self.at(u, 3, 3))['result']
        self.assertEqual(r['range']['start']['line'], 1)
        self.assertEqual(c.formatted(u, 'program p;\nvar class_: Integer;\nbegin\n  class_ := 1;\nend.\n'),
                         'program p;\n\nvar\n  class_: Integer;\n\nbegin\n  class_ := 1;\nend.\n')

    def test_formatting_preserves_the_bound_document(self):
        c = self.start_fpc()
        src = 'program p;\n{$mode objfpc}\nvar Value:integer;\nbegin value:=1 end.\n'
        u = c.open(os.path.join(self.ws, 'p.pas'), src)
        self.assertEqual(self.errors(c, u), [])
        params = {'textDocument': {'uri': u}}
        before = c.request('textDocument/documentSymbol', params)['result']
        formatted = c.formatted(u, src)
        self.assertIn('Value: Integer;', formatted)
        self.assertIn('Value := 1;', formatted)
        self.assertEqual(c.request('textDocument/documentSymbol', params)['result'], before)
        self.assertEqual(c.formatted(u, src), formatted)
        upper = src.replace('begin', 'BEGIN').replace('end.', 'END.')
        c.change(u, upper, 2)
        self.assertEqual(self.errors(c, u), [])
        self.assertEqual(c.formatted(u, upper), formatted)

    def test_formatting(self):
        c = self.start_fpc()
        src = ('unit u;\n{$mode objfpc}\n{$H+}\n\ninterface\n\ntype\n  TFoo = class\n  private\n    FX: Integer;\n'
               '  public\n    property X: Integer read FX;\n  end;\n\nimplementation\n\nend.\n')
        u = c.open(os.path.join(self.ws, 'u.pas'), src)
        self.assertEqual(c.fmt(u)['result'], [])
        messy = src.replace('  private\n    FX: Integer;', 'private FX:integer;').replace('    property', 'property')
        c.change(u, messy, 2)
        self.assertEqual(c.formatted(u, messy), src)


if __name__ == '__main__':
    unittest.main()
