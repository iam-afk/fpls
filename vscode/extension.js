const vscode = require('vscode');
const { LanguageClient, TransportKind } = require('vscode-languageclient/node');

let client;

async function activate(context) {
  const config = vscode.workspace.getConfiguration('fpls');
  const command = config.get('serverPath') || 'fpls';
  const outputChannel = vscode.window.createOutputChannel('fpls');
  context.subscriptions.push(outputChannel);

  client = new LanguageClient('fpls', 'fpls', { command, transport: TransportKind.stdio }, {
    documentSelector: [{ scheme: 'file', language: 'pascal' }],
    initializationOptions: {
      toolchain: config.get('toolchain'),
      stubDir: config.get('stubDir'),
      typeDiagnostics: config.get('typeDiagnostics'),
      inlayHints: {
        parameters: config.get('inlayHints.parameters'),
        constants: config.get('inlayHints.constants'),
        endLabels: config.get('inlayHints.endLabels'),
      },
    },
    outputChannel,
  });

  try {
    await client.start();
  } catch (error) {
    outputChannel.appendLine(String(error));
    void vscode.window.showErrorMessage(
      `Could not start fpls (${command}). Check fpls.serverPath and the fpls output channel.`
    );
  }
}

async function deactivate() {
  await client?.dispose();
}

module.exports = { activate, deactivate };
