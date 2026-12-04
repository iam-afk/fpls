const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const vscode = require('vscode');

async function run() {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'fpls-vscode-'));
  try {
    const extension = vscode.extensions.getExtension('iam-afk.fpls');
    assert.ok(extension, 'fpls should be installed and enabled');
    assert.equal(extension.isActive, false, 'fpls should wait for a Pascal file');

    await fs.writeFile(path.join(dir, 'TPC.EXE'), '');
    const config = vscode.workspace.getConfiguration('fpls');
    const target = vscode.ConfigurationTarget.Global;
    await config.update('serverPath', path.resolve(__dirname, '../build/fpls'), target);
    await config.update('toolchain', dir, target);
    await vscode.workspace.getConfiguration().update('[pascal]', {
      'files.encoding': 'cp866',
      'files.eol': '\r\n',
    }, target);

    const file = path.join(dir, 'Demo.PAS');
    const greeting = '\x8f\xe0\xa8\xa2\xa5\xe2';
    const source = ['program Demo;', 'var Count: Integer;', 'begin', `Count:=1; {${greeting}}`, 'end.', ''];
    await fs.writeFile(file, source.join('\r\n'), 'latin1');
    const document = await vscode.workspace.openTextDocument(file);
    assert.equal(document.languageId, 'pascal');
    assert.equal(document.eol, vscode.EndOfLine.CRLF);
    assert.match(document.getText(), /Привет/);
    await vscode.window.showTextDocument(document);
    await waitFor(() => extension.isActive, 'opening a Pascal file should activate fpls');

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

    const edit = new vscode.WorkspaceEdit();
    edit.set(document.uri, edits);
    assert.ok(await vscode.workspace.applyEdit(edit));
    assert.ok(await document.save());
    const saved = await fs.readFile(file, 'latin1');
    assert.match(saved, /Count := 1;/);
    assert.ok(saved.includes(greeting), 'formatting should preserve CP866');
    assert.doesNotMatch(saved, /(?<!\r)\n/, 'formatting should preserve CRLF');

    const broken = path.join(dir, 'Broken.pas');
    await fs.writeFile(broken, 'program Broken;\r\nbegin\r\n');
    const brokenDocument = await vscode.workspace.openTextDocument(broken);
    await vscode.window.showTextDocument(brokenDocument);
    await waitFor(() => vscode.languages.getDiagnostics(brokenDocument.uri)
      .some(d => d.severity === vscode.DiagnosticSeverity.Error), 'fpls should report a syntax error');
    console.log('fpls smoke test passed');
  } finally {
    await fs.rm(dir, { recursive: true, force: true });
  }
}

async function waitFor(condition, message) {
  const deadline = Date.now() + 5000;
  while (!condition()) {
    assert.ok(Date.now() < deadline, message);
    await new Promise(resolve => setTimeout(resolve, 50));
  }
}

module.exports = { run };
