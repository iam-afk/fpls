#!/usr/bin/env python3
"""Protocol tests of the project index: units in subfolders of the workspace.
Run: python3 tests/lsp/run.py DIR test_index   (or this file with DIR; see test_lsp)"""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_lsp import Base                                              # noqa: E402

UNIT = 'unit %s;\ninterface\nvar V%s: Integer;\nprocedure P%s;\nimplementation\nprocedure P%s;\nbegin\nend;\nend.\n'


def unit(name):
    return UNIT % (name, name, name, name)


class Workspace(Base):
    needs_tpl = False

    def fresh(self):
        d = tempfile.mkdtemp(dir=self.tmp)                     # every test its own workspace
        self.root = d
        return d

    def put(self, rel, text):
        p = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f:
            f.write(text.encode('cp866'))
        return p

    def test_unit_in_subfolder_is_known_and_navigable(self):
        self.fresh()
        self.put('lib/core/alpha.pas', unit('Alpha'))
        c = self.start(root=self.root)
        src = 'program m;\nuses Alpha;\nbegin\n  PAlpha;\n  VAlpha := 1;\n  Unknwn := 2;\nend.\n'
        u = c.open(os.path.join(self.root, 'm.pas'), src)
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        self.assertEqual([x['message'] for x in m['params']['diagnostics']], ["unknown identifier 'Unknwn'"])
        r = c.request('textDocument/definition', {'textDocument': {'uri': u}, 'position': {'line': 3, 'character': 3}})['result']
        loc = r[0] if isinstance(r, list) else r
        self.assertTrue(loc['uri'].lower().endswith('lib/core/alpha.pas'), loc)

    def test_uses_completion_offers_project_units(self):
        self.fresh()
        self.put('zlib/Zeta.pas', unit('Zeta'))
        c = self.start(root=self.root)
        u = c.open(os.path.join(self.root, 'm.pas'), 'program m;\nuses Ze\nbegin\nend.\n')
        r = c.request('textDocument/completion', {'textDocument': {'uri': u}, 'position': {'line': 1, 'character': 7}})['result']
        items = r['items'] if isinstance(r, dict) else r
        self.assertIn('Zeta', [i['label'] for i in items])

    def test_unit_created_later_is_picked_up_after_a_watched_files_event(self):
        self.fresh()
        c = self.start(root=self.root)
        u = c.open(os.path.join(self.root, 'm.pas'), 'program m;\nuses Later;\nbegin\nend.\n')
        m = c.wait_for('textDocument/publishDiagnostics', lambda m: m['params']['uri'] == u)
        self.assertIn("unit 'Later' not found", m['params']['diagnostics'][0]['message'])
        self.put('zsrc/deep/later.pas', unit('Later'))
        c.notify('workspace/didChangeWatchedFiles', {'changes': [{'uri': u, 'type': 1}]})
        m = c.wait_for('textDocument/publishDiagnostics',
                       lambda m: m['params']['uri'] == u and not any('not found' in x['message'] for x in m['params']['diagnostics']))
        self.assertTrue(all(x['severity'] > 2 for x in m['params']['diagnostics']))     # at most the hint 'not used'

    def test_references_reach_files_in_subfolders(self):
        self.fresh()
        self.put('alpha.pas', unit('Alpha'))
        self.put('zsub/user.pas', 'program user;\nuses Alpha;\nbegin\n  PAlpha;\nend.\n')
        c = self.start(root=self.root)
        u = c.open(os.path.join(self.root, 'alpha.pas'), unit('Alpha'))
        r = c.request('textDocument/references', {'textDocument': {'uri': u}, 'position': {'line': 3, 'character': 11},
                                                  'context': {'includeDeclaration': True}})['result']
        self.assertTrue(any(x['uri'].lower().endswith('zsub/user.pas') for x in r), r)


if __name__ == '__main__':
    unittest.main()
