const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const vscode = require('vscode');

async function run() {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'fpls-vscode-'));
  try {
    await fs.writeFile(path.join(dir, 'TPC.EXE'), '');
    const config = vscode.workspace.getConfiguration('fpls');
    const target = vscode.ConfigurationTarget.Global;
    await config.update('serverPath', path.resolve(__dirname, '../build/fpls'), target);
    await config.update('toolchain', dir, target);
    await vscode.workspace.getConfiguration('files').update('encoding', 'cp866', target);

    const file = path.join(dir, 'Demo.PAS');
    await fs.writeFile(file, 'program Demo;\r\nvar Count: Integer;\r\nbegin\r\nCount:=1; {\x8f\xe0\xa8\xa2\xa5\xe2}\r\nend.\r\n', 'latin1');
    const document = await vscode.workspace.openTextDocument(file);
    assert.equal(document.languageId, 'pascal');
    assert.equal(document.eol, vscode.EndOfLine.CRLF);
    assert.match(document.getText(), /Привет/);
    await vscode.extensions.getExtension('iam-afk.fpls').activate();
    await vscode.window.showTextDocument(document);

    const edits = await vscode.commands.executeCommand(
      'vscode.executeFormatDocumentProvider', document.uri, { tabSize: 2, insertSpaces: true }
    );
    assert.ok(edits?.length, 'fpls should format the document');

    const definitions = await vscode.commands.executeCommand(
      'vscode.executeDefinitionProvider', document.uri, new vscode.Position(3, 1)
    );
    assert.ok(definitions?.some(definition => {
      const uri = definition.targetUri ?? definition.uri;
      const range = definition.targetSelectionRange ?? definition.range;
      return uri.fsPath === file && range.start.line === 1;
    }), 'fpls should locate the declaration of Count');

    const broken = path.join(dir, 'Broken.pas');
    await fs.writeFile(broken, 'program Broken;\r\nbegin\r\n');
    const brokenDocument = await vscode.workspace.openTextDocument(broken);
    await vscode.window.showTextDocument(brokenDocument);
    const deadline = Date.now() + 5000;
    while (!vscode.languages.getDiagnostics(brokenDocument.uri).some(d => d.severity === vscode.DiagnosticSeverity.Error)) {
      assert.ok(Date.now() < deadline, 'fpls should report a syntax error');
      await new Promise(resolve => setTimeout(resolve, 50));
    }
    console.log('fpls smoke test passed');
  } finally {
    await fs.rm(dir, { recursive: true, force: true });
  }
}

module.exports = { run };
