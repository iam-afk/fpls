# fpls для Neovim

Плагин для Neovim >= 0.10: подключает language server `fpls` к исходникам Turbo Pascal 7 и Free Pascal (`*.pas`,
`*.pp`, `*.lpr`, `*.inc`).

Что делает:
- определяет компилятор проекта по опции `toolchain` (как сервер: папка с `TURBO.TPL` / `TPC.EXE` / `TURBO.EXE`
  или в её `BIN` — Turbo Pascal, папка с `source/rtl` (или Debian: `/usr/share/fpcsrc/3.2.2`) и `units/` — Free
  Pascal; без опции — Free Pascal);
- в проекте Turbo Pascal читает и пишет исходники в cp866 с CRLF (кроме файлов с `{$mode ...}` в начале, `*.pp`,
  `*.lpr`); остальное — как есть, в UTF-8;
- `*.inc` — тоже `pascal` (сервер их не проверяет и не форматирует);
- запускает сервер один раз на проект (корень — папка с `TURBO.TPL` или `.git`, иначе папка файла); исходники RTL,
  открытые из проекта Free Pascal (переход к определению), остаются у его сервера;
- форматирует при сохранении (файл с синтаксическими ошибками сохраняется как есть);
- включает inlay hints и цвета для семантических токенов.

## Установка

Сервер: `make` в корне репозитория собирает `build/fpls`. Плагин сам находит его рядом с собой (`../build/fpls`);
иначе запускает `fpls` из `PATH`, или путь можно задать в `server`.

lazy.nvim:

```lua
{
  dir = '~/developer/minor/dos/fpls/nvim',
  config = function()
    require('fpls').setup({ toolchain = 'C:/TP' })
  end,
}
```

Без менеджера плагинов — в `init.lua`:

```lua
vim.opt.rtp:prepend('~/developer/minor/dos/fpls/nvim')
require('fpls').setup({ toolchain = 'C:/TP' })
```

## Настройки

```lua
require('fpls').setup({
  server = { '/путь/к/fpls' },   -- по умолчанию ../build/fpls рядом с плагином или fpls из PATH
  toolchain = 'C:/TP',            -- папка Turbo Pascal (BIN/TURBO.TPL, UNITS), TURBO.TPL или установка Free Pascal 3.2.2
                                  -- (с source/); или функция от корня проекта, которая возвращает путь или nil;
                                  -- nil — Free Pascal, сервер ищет /usr/lib/fpc/3.2.2 сам
  stub_dir = nil,                 -- куда писать заглушки модулей из TPU; по умолчанию ~/.cache/fpls/stubs
  type_diagnostics = true,        -- ошибки типов; false — только имена
  inlay_hints = { parameters = true, constants = true, end_labels = 25 },   -- false — выключить все
  format_on_save = true,
})
```

Разные проекты — разные компиляторы:

```lua
require('fpls').setup({
  toolchain = function(root)
    if root:find('/dos/') then
      return '~/dos/TP'
    end
  end,
})
```

`end_labels` — имя подпрограммы после её `end`, если она не короче стольких строк (0 — не показывать).
Форматирование без опций; `:lua vim.lsp.buf.format()` — по запросу.
