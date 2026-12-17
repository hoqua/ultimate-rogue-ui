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
| `app` | ничего | всё ниже | вызывает `Enable` у фич и регистрирует `/rui` |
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
		Spells.lua       ID по рангам: SnD, Garrote, Rupture, Sap, Death Mark…
		Items.lua        яды, камни, коробки
		Sounds.lua       FileDataID пресетов звука
	platform/
		Secret.lua       isSecret(v) через pcall(issecretvalue, v)
		Combat.lua       очередь «после боя» на PLAYER_REGEN_ENABLED
		Events.lua       Listen(handlers, unit) возвращает объект со Stop()
		Feature.lua      реестр фич и их жизненный цикл
		Store.lua        RogueUIDB: значения по умолчанию, миграции, доступ по id фичи
		Bags.lua         сканирование сумок; нужно weapons и lockpick
		Sound.lua        PlaySoundFile по имени пресета
	ui/
		Theme.lua        текущая тема и пересборка вида живых виджетов
		themes/
			Blizzard.lua
			Tech.lua
			Minimal.lua
		widgets/
			AuraIcon.lua     слот AuraContainer: иконка, полоса длительности, звук спадания
			Bar.lua          StatusBar с секретным SetValue и метками
			Pips.lua         точки комбо: StatusBar с SetMinMaxValues(i-1, i)
			Indicator.lua    значок по секретному bool через SetAlphaFromBoolean
			ActionButton.lua защищённая кнопка; атрибуты меняются через Combat
			Menu.lua         выбор предмета, только вне боя
		anchors/
			Screen.lua       перетаскиваемая точка на экране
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
		layout = { to = "screen", point = { "CENTER", "UIParent", "CENTER", -220, 40 } },
	},
	options = {
		{ key = "slots", kind = "range", min = 1, max = 2 },
		{ key = "sound", kind = "sound" },
	},
})

function Sap:OnEnable(db)  end -- создать виджеты, подписаться на события
function Sap:OnDisable()   end -- остановить события, спрятать виджеты
function Sap:OnSettings(db) end -- настройки поменялись
```

- `db` это `RogueUIDB.features.sap`. Значения по умолчанию в него уже подставлены. Других частей `RogueUIDB` фича не видит.
- Реестр вызывает `OnEnable` и `OnDisable` через очередь «после боя». Фича не проверяет `InCombatLockdown` сама.
- На смену темы фича не реагирует. Виджеты пересобирают свой вид сами.
- Окно настроек строится из `options` всех фич. Новая настройка добавляется одной строкой в `options`.

## Владельцы состояния

| Состояние | Владелец | Остальные |
|---|---|---|
| Текущая тема | `shared/ui/Theme.lua` | Виджеты получают вид от темы. Фичи о теме не знают |
| Настройки фичи | эта фича, через `db` | Окно настроек пишет только через схему `options` |
| Положение элемента | якорь в `shared/ui/anchors` | Хранится в `db.layout` фичи. Пишет туда только якорь |
| Закреплены ли рамки | `shared/ui/anchors/Screen.lua` | Хранится в `RogueUIDB.locked`. `/rui lock` и `/rui unlock` вызывают `SetLocked` |
| Отложенные защищённые изменения | `shared/platform/Combat.lua` | Все остальные ставят изменения в его очередь |
| Секретные значения | виджеты `shared/ui/widgets` | В Lua-логику фич не попадают |
| Что лежит в сумках | `shared/platform/Bags.lua` | `weapons` и `lockpick` подписываются на изменения |
| Какой яд нанесён | `features/weapons` | API этого не сообщает. Фича запоминает, что нанесла сама |
| Версия настроек и миграции | `shared/platform/Store.lua` | Фичи не мигрируют свои данные сами |

## Как фичи связаны

Напрямую фичи не связаны. Всё общее лежит в `shared`:

| Фича | ui | platform |
|---|---|---|
| resources | `Bar`, `Pips`, якоря `Screen` и `Nameplates` | `Events` |
| trackers | `AuraIcon`, якорь `Screen` | `Events`, `Sound` |
| sap | `AuraIcon`, якорь `Screen` | `Events`, `Sound` |
| combat-indicator | `Indicator`, якорь `Nameplates` | `Secret` |
| cc-portrait | `AuraIcon`, якорь `Portrait` | |
| stealth-guard | `AuraIcon`, якорь `Screen` | `Events`, `Sound` |
| dr | `AuraIcon`, якоря `Portrait` и `Nameplates` | `Events` |
| weapons | `ActionButton`, `Menu`, якорь `Screen` | `Bags`, `Combat`, `Sound` |
| lockpick | `ActionButton`, якоря `Bags` и `Trade` | `Bags`, `Combat` |
| settings | все виджеты для превью | `Feature` (схемы), `Store` |

`Nameplates` нужен двум фичам, `Bags` тоже двум. Поэтому оба лежат в `shared`. Чтение зачарования оружия нужно только `weapons`, поэтому живёт в её папке.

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
