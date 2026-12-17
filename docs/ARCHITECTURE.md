# Архитектура RogueUI

Здесь описано, как устроен код RogueUI: какие в нём есть слои, что входит в фичу и кто владеет каким состоянием. Какие функции входят в аддон и почему, описано в [DESIGN.md](DESIGN.md).

## Что задаёт форму кода

Форму кода задают четыре свойства клиента и WoW. Остальные решения выводятся из них.

1. **В бою значения секретные.** Таймеры аур, комбо-поинты, энергию и GUID аддон может только передать во встроенный виджет игры: `AuraContainer`, `StatusBar:SetValue`, `SetAlphaFromBoolean`. Поэтому для боевых данных источник и отображение совпадают. Аура «читается» тем самым виджетом, который её показывает.
2. **Защищённые действия запрещены в бою.** Атрибуты защищённых кнопок, `C_UnitAuras.AddAuraSound` и перемещение рамок меняются только вне боя.
3. **Модулей нет.** Все файлы аддона получают одну общую таблицу `local ADDON, ns = ...`. Порядок загрузки задаёт список файлов в `RogueUI.toc`. Границу между частями обеспечивает только то, что каждая часть кладёт в `ns`.
4. **Три темы на всё.** Внешний вид каждого элемента должен переключаться без кода в фичах.

## Два варианта

**Вариант А. Сначала слои.** Папки верхнего уровня `Data/`, `Widgets/`, `Themes/`, `Anchors/`, `Features/`. Это прошлый набросок из DESIGN.md. Одна фича размазана по папкам: у Sap ID заклинаний лежат в `Data/Trackers.lua`, а логика в `Features/Sap.lua`. Чтобы изменить или удалить фичу, нужно править несколько папок. Ничто не мешает одной фиче вызвать другую.

**Вариант Б. Сначала фичи, под ними общие слои.** Фича лежит в одной папке `features/<id>/` и владеет всем своим: списком заклинаний, настройками по умолчанию, событиями, схемой настроек, тем, из каких виджетов она собрана. Под фичами лежат общие слои `shared/ui`, `shared/platform` и `shared/data`, которые ничего не знают о конкретных фичах. Фича ничего не кладёт в `ns`, поэтому другая фича не может её вызвать.

Выбран вариант Б. Фича удаляется вместе с папкой и строками в `RogueUI.toc`. Запрет на вызовы между фичами следует из устройства `ns`, а не из договорённости. Так же устроен rogue-royal: `feature-*` поверх общих `libs/shared`.

## Слои

Зависимости идут только вниз. Слой не знает о слоях выше себя.

```
app/                 запуск: настройки, включение фич, /rui
features/<id>/       по папке на фичу; не видят друг друга
shared/ui/           тема, виджеты, якоря; не знает о разбойнике
shared/platform/     реестр фич, настройки, очередь «после боя», сумки, звук
shared/data/         ID заклинаний, предметов и звуков; только константы
```

| Слой | Кладёт в `ns` | Может использовать | Единственный, кто |
|---|---|---|---|
| `app` | ничего | всё ниже | вызывает `EnableAll` и регистрирует `/rui` |
| `features/<id>` | ничего, регистрируется через `ns.platform.Feature` | `ui`, `platform`, `data` | знает правила своей фичи |
| `shared/ui` | `ns.ui` | `platform`, `data` | касается секретных значений и знает о теме |
| `shared/platform` | `ns.platform` | `data` | меняет защищённое состояние и пишет в `RogueUIDB` |
| `shared/data` | `ns.data` | ничего | хранит ID |

Код переходит в `shared` только тогда, когда он нужен второй фиче. Пока у кода один пользователь, он живёт в папке этой фичи.

## Дерево файлов

```
RogueUI.toc
app/
	Init.lua             ADDON_LOADED: Store.Init, включение фич
	Slash.lua            /rui и подкоманды
shared/
	data/
		Spells.lua       ID по рангам, длительности Sap, категории DR, Set
		Items.lua        яды, камни, прочие предметы разбойника
		Sounds.lua       пресеты звука: id, подпись, FileDataID
	platform/
		Secret.lua       Secret.Is(v) и Secret.AurasReadable()
		Store.lua        RogueUIDB: значения по умолчанию, миграции, доступ по id фичи
		Events.lua       Listen(handlers, unit) возвращает объект со Stop()
		Combat.lua       очередь «после боя» на PLAYER_REGEN_ENABLED
		Feature.lua      реестр фич: жизненный цикл, схема настроек, включение и настройки из окна
		Bags.lua         содержимое сумок и подписка на изменения
		Sound.lua        пресет сейчас или клиентом при спадании ауры
	ui/
		Theme.lua        текущая тема и пересборка вида живых виджетов
		themes/
			Blizzard.lua     вид клиента
			Minimal.lua      плоские рамки в 1 пиксель
			Tech.lua         почти чёрные панели, тонкие голубые линии и свечение, углы, узкий шрифт
		widgets/
			Bar.lua          StatusBar с секретным SetValue и метками
			Pips.lua         точки комбо: StatusBar с SetMinMaxValues(i-1, i)
			AuraIcon.lua     AuraIcon и EnchantIcon: ауры и зачарование оружия через AuraContainer
			Indicator.lua    значок по секретному bool через SetAlphaFromBoolean
			ActionButton.lua защищённая кнопка; атрибуты меняются через Combat
			Menu.lua         контекстное меню клиента, только вне боя
		anchors/
			Screen.lua       точка на экране; без замка показывает плашку с названием фичи
			Nameplates.lua   полоса здоровья плашки: Blizzard, Plater или запасной вариант
			Portrait.lua     TargetFrame.TargetFrameContainer.Portrait
			Bags.lua         рядом с сумкой
			Trade.lua        рядом с TradeRecipientItem7
features/
	resources/           энергия с метками и комбо-точки, вместе или раздельно
	trackers/            SnD, Garrote, Rupture, Expose Armor, Adrenaline Rush, Blade Flurry, Death Mark
	sap/                 Sap на двух целях: таймер от каста, слоты по GUID
	combat-indicator/    значок «в бою» у плашки врага
	cc-portrait/         крупный контроль на портрете цели
	stealth-guard/       дебаффы, которые не дают уйти в стелс или выбьют из него
	dr/                  диминишинг твоего контроля на цели
	weapons/             яды и камни: нанести, выбрать, заряды и предупреждение
	lockpick/            кнопка у сумки и в окне обмена
	settings/            окно настроек из схем всех фич
dev/
	Probe.lua            /rui probe
```

Death Mark входит в `trackers` как запись с крупным виджетом `size = "big"`. Отдельной фичей он станет, только если получит своё поведение.

## Контракт фичи

Фича объявляет себя одним вызовом. Всё остальное о ней узнаёт реестр.

```lua
-- features/sap/Sap.lua
local _, ns = ...
local ui, platform, data = ns.ui, ns.platform, ns.data

local Sap = platform.Feature("sap", {
	title = "Sap",
	defaults = {
		enabled = true,
		slots = 2,
		sound = "alarm3",
		layout = { point = { "CENTER", "UIParent", "CENTER", -220, 40 } },
	},
	options = {
		{ key = "slots", kind = "range", label = "Целей", min = 1, max = 2, step = 1 },
		{ key = "sound", kind = "sound", label = "Звук, когда Sap спал" },
	},
})

function Sap:OnEnable(db)   end -- создать виджеты, применить db, подписаться на события
function Sap:OnDisable()    end -- остановить подписки, спрятать виджеты
function Sap:OnSettings(db) end -- настройка поменялась, пока фича включена
```

- `id` уникален. `title` пишется по-русски: его показывают окно настроек и плашка над рамкой без замка.
- `defaults.enabled` обязателен и равен `true` или `false`.
- `db` это `RogueUIDB.features.sap`. Значения по умолчанию в него уже подставлены. Список, например аргументы `SetPoint`, считается одним значением: сохранённый список заменяет список по умолчанию целиком. Других частей `RogueUIDB` фича не видит.
- `options` описывает настройки для окна. У каждой есть `key` из `defaults`, `kind` и `label` по-русски. Виды настроек:
  - `toggle`: `true` или `false`.
  - `range`: число, нужны `min`, `max` и `step`.
  - `select`: одно из `values`, списка `{ value = ..., label = "..." }`.
  - `sound`: `id` пресета из `ns.data.sounds` или `false`, то есть без звука.
- Ошибка в `spec` срабатывает как `assert` при загрузке файла фичи. До окна настроек она не доходит.
- Реестр вызывает `OnEnable(db)`, когда фича включается, и `OnDisable()`, когда выключается. `OnSettings(db)` он вызывает после `SetOption`, и только у включённой фичи. Все три вызова идут через очередь «после боя». Фича не проверяет `InCombatLockdown` сама.
- `OnEnable` применяет весь `db`. Настройка, изменённая у выключенной фичи, доходит до неё только так. Обычно `OnEnable` вызывает `self:OnSettings(db)`.
- После `OnDisable` снова может прийти `OnEnable`. Виджеты создаются один раз, `bar = bar or ui.Bar(...)`, а подписки каждый раз новые.
- `AuraIcon`, `EnchantIcon` и `ActionButton` создаются только в `OnEnable` и `OnSettings`: эти вызовы идут вне боя. В обработчике события виджеты не создаются.
- Рамка на экране ставится через `ui.anchors.Screen(frame, db.layout, self.title)`. `db.layout` это `{ point = { точка, "UIParent", точка, x, y } }`, и меняет его только якорь. Другие якоря снимают рамку с экрана сами.
- Секретное значение фича передаёт в виджет как есть: `Bar:SetValue`, `Pips:SetValue`, `Indicator:SetActive`, `ActionButton:SetCount`. Сравнивать, складывать и склеивать его со строкой нельзя. Проверить значение можно через `platform.Secret.Is`.
- На смену темы фича не реагирует. Виджеты пересобирают свой вид сами. Всё видимое собирается из виджетов `ns.ui`, потому что своя текстура фичи с темой не меняется.

## API общих слоёв

Всё перечисленное ниже фича получает из `ns.data`, `ns.platform` и `ns.ui`. Аргументы в фигурных скобках это поля таблицы `opts`. Объект со `Stop()` прекращает ровно ту подписку, которая его вернула.

### `ns.data`

- `spells.<имя>`: список ID по рангам, первый ранг первым. Имена: `sliceAndDice`, `rupture`, `garrote`, `sap`, `kidneyShot`, `cheapShot`, `gouge`, `blind`, `deathMark`, `adrenalineRush`, `bladeFlurry`, `exposeArmor`, `faerieFire`, `pickLock`, `vanish`, `stealth`, `shank`, `poised`, `evasion`, `sprint`, `kick`.
- `sapDurations[spellID]`: длительность Sap этого ранга в секундах.
- `drCategories.<категория>`: списки ID по категориям DR: `stun`, `kidneyShot`, `incapacitate`, `disorient`.
- `Set(list, ...)`: таблица `{ [id] = true }` из всех списков. В таком виде фильтры `AuraContainer` принимают ID.
- `poisons`: список `{ itemID, spellID, kind, rank }`, где `kind` это `instant`, `deadly`, `crippling`, `wound` или `mindNumbing`.
- `stones`: список `{ itemID, kind }`, где `kind` это `sharpening` или `weight`. Слабые камни идут первыми.
- `items.thistleTea`, `items.flashPowder`: itemID.
- `sounds`: список пресетов `{ id, label, file }` в том порядке, в каком их показывает окно настроек. `file` это FileDataID.

### `ns.platform`

- `Secret.Is(value)`: `true`, если значение секретное.
- `Secret.AurasReadable()`: можно ли сейчас читать ауры из Lua. Нельзя в бою, в боях с боссами и в PvP-матчах: там чтение бросает ошибку и портит аддон. Каждое чтение аур проверяет это первым.
- `Combat.Run(fn)`: вызывает `fn` сейчас, а в бою ставит в очередь до его конца. Ошибка в `fn` уходит в обработчик ошибок и не останавливает следующие вызовы.
- `Events.Listen(handlers, unit)`: вызывает `handlers[event](...)`. С `unit` события `UNIT_` приходят только для него. Возвращает объект со `Stop()`.
- `Feature(id, spec)`: регистрирует фичу и возвращает объект для `OnEnable`, `OnDisable` и `OnSettings`.
- `EnableAll()`: загружает настройки всех фич и включает включённые. Его вызывает только `app/Init.lua`.
- `Features()`: список `{ id, title, options, db }` в порядке загрузки. `db` можно читать, а менять только через `SetOption`.
- `SetEnabled(id, enabled)`: сохраняет выбор сразу. Фича включается или выключается сейчас или после боя.
- `SetOption(id, key, value)`: сохраняет настройку, объявленную в `options`, сразу. `OnSettings` приходит сейчас или после боя.
- `Store.Init()`, `Store.Feature(id, defaults)`, `Store.Get(key)`, `Store.Set(key, value)`: доступ к `RogueUIDB` для `app`, реестра, темы и якорей. Фичи их не вызывают.
- `Bags.Items()`: список `{ bag, slot, itemID, link }` всех занятых ячеек рюкзака и сумок.
- `Bags.OnChange(fn)`: вызывает `fn()` после изменений в сумках, один раз на пачку изменений. Возвращает объект со `Stop()`.
- `Sound.Play(id)`: играет пресет из `ns.data.sounds` в канале Master. Неизвестный `id` и `false` ничего не играют.
- `Sound.OnAuraRemoved(unit, spellIDs, id)`: клиент сам играет пресет, когда любая аура из `spellIDs` спадает с `unit`, в бою тоже. Звук регистрируется сейчас или после боя. Возвращает объект со `Stop()`.

### `ns.ui`

- `Theme.Names()`: имена тем по алфавиту: `blizzard`, `minimal`, `tech`.
- `Theme.Current()`: имя текущей темы.
- `Theme.Set(name)`: меняет тему и пересобирает вид всех виджетов. Кнопки аур и защищённые кнопки меняют вид после боя. Для неизвестного имени возвращает `false`.
- `Theme.Track(widget, kind, restyleOutOfCombat)`, `Theme.Refresh(widget)`, `Theme.Extra(widget, name, create)`: только для виджетов и тем внутри `shared/ui`.

Виджет это рамка. Размер и место ей задаёт фича, а вид задаёт тема.

- `Bar(parent, { kind, text })`: полоса. `kind` выбирает цвет ресурса, например `"energy"`. `text = true` выводит значение текстом.
  - `bar:SetRange(low, high)`, `bar:SetValue(value)`: значение может быть секретным.
  - `bar:SetMarks(values, max)`: вертикальные метки на `values` из `max`, например цены способностей. Числа обычные.
- `Pips(parent, { count })`: ряд точек комбо, по умолчанию 5. Точки делят ширину рамки поровну.
  - `pips:SetValue(points)`: значение может быть секретным. `pips:SetCount(count)` меняет число точек.
- `AuraIcon(parent, { unit, filter, spellIDs, candidate, size, max, grow })`: одна аура при `max = 1` или ряд до 10 аур. `filter` это фильтр клиента, например `"HARMFUL|PLAYER"`. `spellIDs` пропускает только эти ауры, и клиент применяет его только к полезным аурам на союзниках и к вредным на врагах. `candidate` это прочие фильтры кандидатов `AuraContainer`. `size` равен `"normal"` (32) или `"big"` (56). `grow` задаёт направление ряда: `RIGHT`, `LEFT`, `UP` или `DOWN`. Рамка сразу имеет размер `max` иконок.
  - `icon:SetUnit(unit)`, `icon:SetCandidate(candidate)`: применяются сейчас или после боя. `spellIDs` остаются прежними.
- `EnchantIcon(parent, { slot, size })`: временное зачарование оружия, например яд, в слоте `MainHand` или `OffHand`. Показывает иконку, время и заряды, в бою тоже.
- `Indicator(parent, { icon, size })`: значок, по умолчанию 16 пикселей. Создаётся скрытым.
  - `indicator:SetActive(active)`: показывает или прячет значок. Значение может быть секретным.
- `Label(parent, { size })`: одна строка текста, `size` равен `"normal"` или `"big"`. Шрифт задаёт тема.
  - `label:SetText(text)`, `label:SetTone(tone)`: `tone` это `normal`, `good`, `warn` или `bad`, цвет для него задаёт тема.
- `ActionButton(parent, { name })`: защищённая кнопка 36 пикселей. `name` начинается с `RogueUI`, тогда макрос может нажать её через `/click`.
  - `button:SetAttributes(attributes)`: атрибуты применяются сейчас или после боя, `false` стирает атрибут.
  - `button:SetIcon(texture)`, `button:SetCount(count)`, `button:SetCooldown(start, duration)`: `count` может быть секретным, `nil` его стирает.
- `AuraList(parent, { size, max, grow })`: ряд иконок, который заполняет Lua из ауры, прочитанной вне боя. Вид как у `AuraIcon`.
  - `list:SetAuras(auras)`: список `AuraData`. Нужен там, где `AuraIcon` не умеет отбирать ауры, например вредные ауры на игроке по `spellID`.
- `Menu(owner, items)`: контекстное меню клиента. `items` это список `{ text, icon, checked, onClick }`, и пункт с `checked` рисуется переключателем. Меню открывается только вне боя и возвращает, открылось ли оно. Во всех темах оно выглядит одинаково.

Якоря лежат в `ns.ui.anchors`. `Screen`, `Portrait`, `Bags` и `Trade` ставят рамку сейчас или после боя, поэтому подходят и защищённым кнопкам. `Nameplates.Attach` ставит рамку сразу, в бою тоже.

- `Screen(frame, layout, title)`: ставит рамку на `UIParent` в `layout.point`. Без замка над рамкой видна плашка с `title`. Перетаскивание плашки двигает рамку и сохраняет `layout.point`.
- `Unpin(frame)`: снимает рамку с экранного якоря. Остальные якоря вызывают его сами.
- `IsLocked()`, `SetLocked(locked)`: закреплены ли рамки на экране.
- `Nameplates.HealthBar(unit)`: полоса здоровья плашки, Plater или Blizzard. Если полосу не найти, возвращает саму плашку, а без плашки `nil`.
- `Nameplates.Attach(frame, unit, side, offset)`: ставит рамку снаружи полосы здоровья, со стороны `TOP`, `BOTTOM`, `LEFT` или `RIGHT`, на `offset` пикселей. Рамка становится дочерней у плашки и прячется вместе с ней. Только для обычных рамок. Возвращает `false` и прячет рамку, если плашки нет или она не дала себя прочитать.
- `Nameplates.Watch({ added, removed })`: `added(unit, plate)` и `removed(unit)` приходят при появлении и исчезновении плашек. Плашки, которые уже на экране, сразу приходят в `added`. Возвращает объект со `Stop()`.
- `Portrait(frame)`: кладёт рамку на портрет цели в его размер. Возвращает `false`, если `TargetFrame` нет, например его заменил другой аддон.
- `Bags(frame)`: ставит рамку над кнопкой рюкзака.
- `Trade(frame)`: ставит рамку справа от последней ячейки собеседника в окне обмена.

## Владельцы состояния

| Состояние | Владелец | Остальные |
|---|---|---|
| Текущая тема | `shared/ui/Theme.lua` | Виджеты получают вид от темы. Окно настроек читает `Theme.Current` и меняет через `Theme.Set`. Фичи о теме не знают |
| Настройки фичи | эта фича, через `db` | Окно настроек пишет только через `SetOption` и `SetEnabled` |
| Положение элемента | якорь в `shared/ui/anchors` | Хранится в `db.layout` фичи. Пишет туда только якорь |
| Закреплены ли рамки | `shared/ui/anchors/Screen.lua` | Хранится в `RogueUIDB.locked`. `/rui lock`, `/rui unlock` и окно настроек вызывают `SetLocked` |
| Отложенные защищённые изменения | `shared/platform/Combat.lua` | Все остальные ставят изменения в его очередь |
| Секретные значения | виджеты `shared/ui/widgets` | Фича передаёт их в виджет как есть |
| Что лежит в сумках | `shared/platform/Bags.lua` | `weapons` и `lockpick` подписываются через `Bags.OnChange` |
| Звуки при спадании аур | `shared/platform/Sound.lua` | Фича держит объект от `OnAuraRemoved` и вызывает `Stop()` в `OnDisable` |
| Какой яд нанесён | `features/weapons` | API этого не сообщает. Фича запоминает, что нанесла сама |
| Версия настроек и миграции | `shared/platform/Store.lua` | Фичи не мигрируют свои данные сами |

## Как фичи связаны

Напрямую фичи не связаны. Всё общее лежит в `shared`:

| Фича | ui | platform |
|---|---|---|
| resources | `Bar`, `Pips`, `Label`, якоря `Screen` и `Nameplates` | `Events` |
| trackers | `AuraIcon`, якорь `Screen` | `Sound` |
| sap | `AuraIcon`, `Bar`, `Label`, якорь `Screen`, `Nameplates.Watch` | `Events`, `Sound`, `Secret` |
| combat-indicator | `Indicator`, якорь `Nameplates` | `Events` |
| cc-portrait | `AuraIcon`, якоря `Portrait` и `Screen` | |
| stealth-guard | `AuraIcon`, `AuraList`, `Label`, якорь `Screen` | `Events`, `Sound`, `Secret` |
| dr | `Indicator`, `Label`, якоря `Screen` и `Nameplates` | `Events`, `Secret` |
| weapons | `ActionButton`, `EnchantIcon`, `Menu`, якорь `Screen` | `Bags`, `Sound` |
| lockpick | `ActionButton`, якоря `Bags` и `Trade` | `Bags` |
| settings | `Theme`, `Menu`, якоря `IsLocked` и `SetLocked`. `/rui` открывает окно событием `RogueUI.OpenSettings` в `EventRegistry` | `Features`, `SetEnabled`, `SetOption`, `Sound.Play` |

`Nameplates` нужен трём фичам, `Bags` двум. Поэтому оба лежат в `shared`. `EnchantIcon` лежит рядом с `AuraIcon`, потому что это тот же `AuraContainer`. Какой яд нанесён, знает только `weapons`, поэтому это живёт в её папке.

## Порядок загрузки

`RogueUI.toc` перечисляет файлы снизу вверх по слоям: `shared/data`, `shared/platform`, `shared/ui`, `features`, `dev`, `app`. Фичи регистрируются при загрузке файла, а включаются в `app/Init.lua` на `ADDON_LOADED`, когда `RogueUIDB` уже загружена.

## Как правила проверяются

Скрипт `tools/check.sh` запускается перед каждым коммитом и в начале `tools/install.sh`. Если проверка не прошла, `install.sh` ничего не копирует. Скрипт проверяет:

1. Каждый `.lua` компилируется: `luac -p`. `luac` из Homebrew понимает Lua 5.5, а WoW работает на Lua 5.1, поэтому синтаксис новее 5.1 (`goto`, `//`, `<const>`) проверка не ловит.
2. Каждый `.lua` перечислен в `RogueUI.toc`, каждый файл из `RogueUI.toc` существует, и порядок в `RogueUI.toc` идёт по слоям.
3. Файлы в `features/` не присваивают ничего в `ns.` и не обращаются к `ns.features`.
4. `shared/platform` и `shared/data` не обращаются к `ns.ui`. `shared/data` не обращается к `ns.platform`.
5. Нет случайных глобальных переменных. Скрипт ищет запись в `_ENV` (`SETTABUP`) в выводе `luac -l -l` и пропускает только имена из `allowed_globals`: `RogueUIDB` и `SLASH_ROGUEUI1`. Новое имя добавляется туда вместе с причиной. Утечка глобала может задеть защищённый код Blizzard.

Правила записаны в скрипте, а не только здесь. Нарушение ломает проверку, а не ждёт ревью.

В конце `check.sh` запускает `tools/smoke/run.sh`. Он загружает весь аддон в порядке `RogueUI.toc` в заглушку клиента `tools/smoke/client.lua` и прогоняет сценарии из `tools/smoke/scenarios/`, по файлу на группу фич. Каждый сценарий идёт в своём процессе Lua с чистой `RogueUIDB`. Заглушка соблюдает правила клиента: секретное значение бросает ошибку при сравнении, арифметике, склейке и `tostring`, защищённые рамки и кнопки аур в бою отказывают, чтение аур из Lua в бою бросает ошибку. Скрипт печатает `smoke: N scenarios, M failed` и при упавшем сценарии ломает проверку. Новая фича добавляет свои сценарии и заглушки клиентского API, которые ей нужны.
