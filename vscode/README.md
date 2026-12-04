# fpls для Visual Studio Code

Расширение подключает `fpls` к файлам Pascal (`.pas`, `.pp`, `.lpr`): диагностики, переход к определениям,
автодополнение, форматирование и другие возможности сервера. Сам сервер в VSIX не входит. Расширение работает
с файлами на диске в доверенной рабочей области; один экземпляр сервера и один toolchain на окно VS Code.

## Установка

Соберите сервер на Linux с Free Pascal 3.2.2, затем соберите и установите расширение из корня репозитория:

```sh
make build/fpls
cd vscode
npm ci
npx --yes @vscode/vsce package
code --install-extension fpls-0.1.1.vsix
```

Для сборки VSIX используйте Node.js 22 или новее. Добавьте `fpls` в `PATH` редактора или задайте полный путь
к собранному `build/fpls` в настройке `fpls.serverPath`. Для разработки можно запускать `code --extensionDevelopmentPath="$PWD"`
из `vscode/` после `npm ci`, не собирая VSIX.

## Настройки

Без `fpls.toolchain` сервер ищет Free Pascal 3.2.2 с исходниками RTL/FCL. Для Turbo Pascal 7 укажите каталог
установки или путь к `TURBO.TPL`. Как находятся toolchain и модули, описано в [README сервера](https://github.com/iam-afk/fpls#подключение-к-редактору).
Другие настройки: `fpls.stubDir`, `fpls.typeDiagnostics`, `fpls.inlayHints.parameters`, `fpls.inlayHints.constants`,
`fpls.inlayHints.endLabels`. После изменения настроек `fpls.*` выполните **Developer: Reload Window**.
Журнал сервера — канал **fpls** в панели **Output**.

Free Pascal использует UTF-8 и LF. VS Code сам читает и сохраняет файлы; для проекта Turbo Pascal 7 задайте
в `.vscode/settings.json`:

```json
{
  "fpls.toolchain": "/path/to/TP7",
  "[pascal]": {
    "files.encoding": "cp866",
    "files.eol": "\r\n"
  },
  "files.associations": {
    "*.inc": "pascal"
  }
}
```

Ассоциация `*.inc` необязательна: это расширение используется и в других языках. Для уже открытого файла
смените кодировку через **Reopen with Encoding → Cyrillic (CP 866)**, а окончания строк — через индикатор `LF` / `CRLF`.
В смешанном проекте выставляйте кодировку отдельно для файлов Free Pascal и Turbo Pascal.

## Проверка

После сборки сервера и `npm ci` запустите из `vscode/` (нужен графический сеанс VS Code):

```sh
profile=$(mktemp -d)
code --wait --user-data-dir "$profile" --extensions-dir "$profile/extensions" \
  --extensionDevelopmentPath="$PWD" --extensionTestsPath="$PWD/smoke.js"
```

Тест проверяет автоматический запуск `fpls` при открытии файла Pascal, переход к определению и диагностику.
После форматирования и сохранения тест проверяет, что файл сохранил кодировку CP866 и окончания строк CRLF.
