# Дизайн RogueUI

RogueUI заменяет набор отдельных аддонов разбойника на клиенте WoW Forever одним аддоном с общим видом. Документ фиксирует, что умеет клиент, что уже есть на рынке, какие функции входят в аддон и как он устроен.

## Ограничение клиента: секретные значения в бою

Клиент Forever (`wowf` 1.60.1, `## Interface: 16001`, `WOW_PROJECT_ID = 18`) работает на движке Midnight. Это решает почти всё в архитектуре.

- В бою Lua получает «секретные» значения. Это длительность и время окончания аур, комбо-поинты, энергия, GUID. Аддон может передать такое значение в виджет игры, но не может его сравнить или посчитать (`SliceReminder/SapTracker.lua:100-105`, `SliceReminder/EnergyMarkers.lua:277`).
- Лога боя нет. `COMBAT_LOG_EVENT_UNFILTERED` бросает ошибку (`TacoTip/CHANGELOG.md:769`).
- Работают встроенные виджеты:
	- `CreateFrame("AuraContainer", …, "CustomAuraContainerTemplate")` со слотами по `spellID` и полосой длительности (`SliceReminder/SapTracker.lua:172-217`);
	- `StatusBar:SetValue(secret)` для комбо-поинтов и энергии (`ComboPointsOnPlate/ComboPointsOnPlate.lua:803-816`);
	- `C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Removed, …)` для звука при спадании (`SliceReminder/SliceReminder.lua:357-385`).
- Защищённые атрибуты кнопок, `AddAuraSound` и перемещение рамок меняются только вне боя.

Правило для всего кода: в бою аддон ничего не вычисляет сам. Он заранее настраивает виджеты игры и подаёт в них значения. Lua-логика с числами работает только вне боя.

Пути выше указаны относительно `/Applications/World of Warcraft/_forever_/Interface/AddOns/`.

## Рынок

| Функция | Лучший аддон на Forever | Чего не хватает |
|---|---|---|
| Таймеры SnD, Sap | [SliceReminder](https://www.curseforge.com/wow/addons/slicereminder), 4.2K | Sap через focus-макрос сбивает твой focus. Нет тем, нет Death Mark |
| Таймеры по цели | [Roguetimer](https://www.curseforge.com/wow/addons/roguetimer), 3.1K | Отдельный аддон, свой вид |
| Комбо-поинты на плашке | [Combo Points on Plate](https://www.curseforge.com/wow/addons/combo-points-on-plate), 98K | Энергия в другом аддоне. Автор предупреждает о поломках между сборками |
| Отмычка | [EasyLockpick](https://www.curseforge.com/wow/addons/easylockpick), 11.3K | Работает хорошо, это ориентир |
| Death Mark | [DeathMarkLine](https://www.curseforge.com/wow/addons/deathmarkline), 1.6K | Считает урон по здоровью цели, которое клиент скрывает. В группе врёт |
| Большой контроль на портрете | Нет для Forever. Образец [BigDebuffs](https://www.curseforge.com/wow/addons/bigdebuffs) | Место свободно |
| Индикатор боя на плашке | Нет для Forever | Место свободно |
| Яды и камни | [Wick's](https://www.curseforge.com/wow/addons/wicks-poisons-and-things), SliceReminder, Glowing Bars | API не говорит, какой яд на оружии |
| Три темы оформления | Ни у кого | Главное отличие RogueUI |

WeakAuras на Forever нет. Набор отдельных аддонов поэтому неизбежно выглядит вразнобой.

## Функции

Пункты 2–9 взяты из запроса пользователя. Каждый проверен на ограничение из первого раздела.

| # | Функция | Как сделать на Forever | Уверенность |
|---|---|---|---|
| 2 | SnD, Garrote, Rupture, Adrenaline Rush, Blade Flurry, звук при спадании | `AuraContainer` на `player` и `target` + `AddAuraSound` | Подтверждено кодом SliceReminder |
| 2 | Sap на двух целях | Таймер от `UNIT_SPELLCAST_SUCCEEDED` с GUID цели и таблицей длительности по рангам. Вне боя сверка с аурой на плашке. Слоты на `target` и `focus` через `AuraContainer` | Оценка. Свой focus не трогаем |
| 3 | Цель в бою, значок у плашки | `UnitAffectingCombat("nameplateN")` отдаёт обычный `true` или `false` и в бою, и вне боя | Измерено пробой в открытом мире |
| 4 | Комбо-поинты над, под или отдельно от плашки, вместе с энергией или отдельно | Точки на `StatusBar` с `SetMinMaxValues(i-1, i)`. Положение задаёт настройка якоря | Подтверждено кодом CPOnPlate |
| 5 | Отмычка у сумки и в окне обмена | Защищённая кнопка `type=spell`, `target-bag`, `target-slot`. В обмене макрос с `ClickTargetTradeButton(7)` у `TradeRecipientItem7` | Подтверждено кодом EasyLockpick |
| 6 | Три темы: Blizzard, tech, minimal | Таблица тем, см. «Устройство» | Своя работа |
| 7 | Death Mark крупно | Большая иконка с полосой длительности через `AuraContainer` на `target` и свечением. Счётчик урона не делаем: здоровье цели скрыто | Подтверждено для таймера |
| 8 | Большой контроль на портрете в рамке цели, не над персонажем в мире | `AuraContainer` на `target` поверх `TargetFrame.TargetFrameContainer.Portrait` со списком Sap, Kidney Shot, Cheap Shot, Gouge, Blind | Портрет подтверждён, наложение не проверено |
| 9 | Яды и камни: левый клик наносит, правый выбирает | Две защищённые кнопки, по одной на руку: `type1=item`, `target-slot1=16` или `17`. Правый клик открывает меню вне боя. Аддон запоминает, что нанёс сам | Подтверждено кодом SliceReminder |

### Что добавить из рынка

Это самые частые функции в паках разбойника, которых нет в списке выше.

1. **Метки энергии.** Есть примерно в 10 аддонах. Это тик энергии и порог «хватит на удар». Значение энергии секретное, поэтому метки рисуются слоями поверх полосы, без сравнений в Lua. Входит в полосу ресурсов.
2. **Заряды и время ядов.** Есть примерно в 10 аддонах. Это часть пункта 9: время и заряды на иконке руки и предупреждение до спадания.
3. **Expose Armor.** Это одна запись в таблице таймеров, отдельного кода не нужно.

От строки кулдаунов (Vanish, Evasion, Kick) я предлагаю отказаться. На Forever есть встроенный Cooldown Manager, и [гайд Method](https://www.method.gg/wow-forever/class-guides/combat-rogue/interface-addons-and-macros) рекомендует именно его. Своя строка дублировала бы его, а в бою кулдауны тоже секретные.

## Устройство

Слои, папки, контракт фичи и владельцы состояния описаны в [ARCHITECTURE.md](ARCHITECTURE.md). Каждая фича из таблицы выше лежит в своей папке `features/<id>/`. Под фичами лежат общие слои `shared/ui`, `shared/platform` и `shared/data`.

## Порядок работы

Каждый шаг заканчивается проверкой в игре через `/reload`.

1. **Проба клиента.** Команда `/rui probe` печатает, какие значения секретны в бою: `UnitAffectingCombat` на плашке, `GetWeaponEnchantInfo`, наличие `SetAlphaFromBoolean`. Проба закрывает непроверенные строки таблицы функций до того, как под них пишется код.
2. **Каркас.** `app`, `shared/platform`, тема с виджетом `Bar` и якорем `Screen`, проверка `tools/check.sh`. Сразу две темы: Blizzard и minimal. Две темы с первого дня проверяют, что граница между виджетом и темой настоящая.
3. **Ресурсы.** Энергия с метками и комбо-точки. Якоря `screen` и `nameplate`.
4. **Таймеры.** SnD, Rupture, Garrote, Expose Armor и звуки. Death Mark как `BigIcon`.
5. **Sap на двух целях.**
6. **Индикатор боя на плашке и контроль на портрете.**
7. **Яды и камни.**
8. **Отмычка.**
9. **Тема tech и окно настроек.**

## Результаты пробы

`/rui probe` запущена 2026-12-17 в открытом мире, вне боя и в бою. Результаты лежат в `WTF/Account/*/SavedVariables/RogueUI.lua`.

| Что | Вне боя | В бою | Вывод |
|---|---|---|---|
| Ауры цели через `C_UnitAuras.GetAuraDataByIndex` | дебаффа не было | ошибка: «Auras cannot be accessed when secret while tainted by 'RogueUI'» | В бою ауры читает только `AuraContainer`. Сама попытка чтения из Lua бросает ошибку |
| Энергия `UnitPower("player", 3)` | секретная | секретная | Энергию показывает только `StatusBar`. Метки рисуются слоями, без сравнений |
| Комбо `GetComboPoints("player", "target")` | `0` | `4` | В открытом мире читаются. В подземелье нужно проверить |
| GUID цели и плашки | читается | читается | Sap на двух целях можно вести по GUID |
| `UnitAffectingCombat` на плашке | `false` | `true` | Значок боя делается простым `if` |
| `SetAlphaFromBoolean`, `AuraContainer`, `AddAuraSound`, `GetAuraDuration`, портрет цели | есть | есть | Всё нужное для архитектуры на месте |
| `C_Item.GetWeaponEnchantInfo(0)` | нули | нули | Не ясно: на оружии, похоже, не было яда |
| Shank, Poised | 1329549, 1328825 | | ID найдены |
| Thistle Tea | предмет 7676, заклинание Restore Energy 9512 | | Найден в сумке второй пробой |
| Яды в сумке | Instant Poison VI: предмет 8928, заклинание 11340. Deadly Poison IV: предмет 8985, заклинание 11356 | | Совпадает с таблицей GlowingBars |
| Flash Powder | предмет 5140 | | |

## Открытые вопросы

- Повторить пробу в подземелье: комбо-поинты, GUID и `UnitAffectingCombat` там могут стать секретными.
- Повторить пробу с ядом на оружии, чтобы проверить `GetWeaponEnchantInfo`.
- `GetWeaponEnchantInfo` иногда не показывает яды (`SliceReminder/PoisonWatch.lua:7-8`). Нужен запасной путь через подсказку оружия.
- Геометрия плашек в подземельях бывает секретной (`ComboPointsOnPlate/ComboPointsOnPlate.lua:536-545`). Крепление к плашке нужно проверить в подземелье.
