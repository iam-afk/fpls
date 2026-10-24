# Отложенное

Замечания из обзора устройства (2026-10-24). Строки — на момент `a44f39a`.

## Проверить
- CI (`.github/workflows/ci.yml`): `apt install fpc` на Ubuntu кладёт модули в `/usr/lib/x86_64-linux-gnu/fpc/3.2.2`,
  исходники — в `/usr/share/fpcsrc/3.2.2`; `DefaultFpcDir` (`src/fpchain.pas`) их не найдёт, и тесты FPC
  (`tests/tfpc.pas` и др.), вероятно, ignored. Посмотреть в логе CI число ignored; если так — поставить исходники
  и передать `FPLS_FPC` или научить `DefaultFpcDir` раскладке Debian.
- В git лежат бинарники Borland (`testdata/TURBO.TPL`, `GRAPH.TPU`, `python/samples/OBJECTS.TPU`, `VIEWS.TPU`):
  если репозиторий публичный — вопрос лицензии.
- 4 файла RTL / FCL форматируются дольше 20 секунд.

## Владение памятью
- `LoadLibrary` (`src/fpsema.pas`) при изменении TURBO.TPL на диске освобождает старые `TLoader` / образы, а
  провайдеры в `ProvCache` и их `TUnitInfo` на них ещё ссылаются. `FpcLibrary` так же освобождает `FpcLib_` при
  другом корне. Освобождать через «кладбище» или держать ссылку в провайдере.
- Повторный `initialize`: `Index.Free` / `Stubs.Free` при живых провайдерах в кеше (у них ссылка на `Index`),
  `Roots` копится. Отвечать ошибкой на второй `initialize`.

## Устройство
- Биндер переписывает `Tok.Text` (`TBinder.Rewrite`) при любой привязке, не только при нормализации; `ValuePeek`
  из-за этого сохраняет / восстанавливает тексты. Нормализацию — отдельным проходом по `Refs`.
- Глобальные флаги режима: `OutlineFpc` (`src/fplsp.pas`), `PositionsInBytes` рядом с полем `Utf8Positions`.
  Передавать параметром.
- `src/fplsp.pas` ~7,7 тыс. строк, обработчики — `class helper for TServer` в том же модуле (второй helper молча
  скроет первый). Разделить: транспорт / JSON-RPC, outline / семантические токены / hover, обработчики.
- Диспетчеризация: `HandlerName` (`/` -> `_`) + `case` по строкам + отдельные списки `StaleOk`, `FpcRequests`,
  список для `*.inc` в `Handle` — свести в одну таблицу «метод -> обработчик + флаги».
- Ключ `ProviderFor` включает хеши текстов всех открытых документов: правка в любом файле сбрасывает провайдеры
  остальных. Если упрёмся в скорость — ключ по модулям, которые реально используются.
- Три модели типов: `TTInfo` (`fpsema`), `TTy` (`tp7types`, только TP7), `TArgClass` (перегрузки FPC). Перед типом
  выражения в hover для FPC решить, расширять ли `TTy`.
- В `TServer` рядом с `Toolchain` — производные копии `Tpl`, `FpcDir`, `FpcProject`.

## Мелочи
- `TStrMap` без удаления — карта пересобирается вручную в `DropProvider` и дважды в `OnDidClose`. Добавить `Remove`.
- `FCancelled` только растёт: отмена уже отвеченного запроса не удаляется. Отмена проверяется только до начала
  обработки.
- `RefreshDependents`: параметр `OnlyUnits` не используется.
- `fpfmt.SplitLines` (без концов строк), `fplsp.SplitLines` (с концами), `fplsp.SplitNL` (= `fpfmt.SplitLines`);
  `PushStr` скопирован в три модуля; `StrList` лежит в `fpinstall`.
- ~200 добавлений `SetLength(A, Length(A) + 1)`, часть на горячих путях; `TProjectIndex.Refresh` — линейные
  `WasSeen` / `DirIndex`, O(папок²) примерно раз в секунду.
- `ProviderFor`: устаревший провайдер заменяется на месте, а не переезжает в конец LRU.
