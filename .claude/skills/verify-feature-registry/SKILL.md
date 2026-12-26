---
name: verify-feature-registry
description: "Model-check Ultimate Rogue UI's feature registry with TLA+: starting and stopping features across combat, failures, retries and the gate queue, and the arming of secure ActionButtons. Use when a change touches shared/platform/Feature.lua, shared/platform/Gate.lua, ActionButton arming, a feature's protected flag, or adds a feature that makes an ActionButton."
---

# Verify the feature registry

The registry in `shared/platform/Feature.lua` starts and stops every feature as the player toggles it, combat starts
and ends, `OnEnable` or `OnDisable` throws, and `shared/platform/Gate.lua` releases work it held back for combat.
A TLA+ model, `tools/verify/registry/FeatureRegistry.tla`, mirrors that code. TLC checks every order of a few such
events, not just the orders the smoke scenarios write down.

## What it promises

Each property is an `INVARIANT` in the model. Each row says what must hold and what a player sees if it breaks.

| Property | What must hold | What breaks if it does not |
| --- | --- | --- |
| `ProtectedNeverInCombat` | A feature with `protected = true` (weapons, lockpick) never runs `OnEnable`, `OnDisable` or `OnSettings` in combat. | It moves or re-attributes secure buttons in combat; the client blocks it with ADDON_ACTION_BLOCKED. |
| `NoStartOverLeftovers` | `OnEnable` never runs while an earlier `OnEnable` is not cleaned up (`dirty`). | Two sets of widgets and event subscriptions, doubled sounds and frames. |
| `NoStartAsleep` | No feature starts on a class Ultimate Rogue UI is not for (`EnableAll(false)`). | A rogue HUD on a mage. |
| `ButtonDeadWhenStopped` | Between events, an ActionButton carries attributes only while its feature is active. | `/click` or a key binding presses the hidden button of a stopped feature and uses an item. |
| `NeverStuck` | Between events, a feature that is not where the player wants it has a retry subscribed or its reconcile queued for after combat. | A feature stays off or half started until the next `/reload`. |
| `OneStepPerDrain` | The drain after combat does at most one start-or-stop for a feature, however often it was toggled in combat; a failed start is retried only after the gate's next event. | A broken `OnEnable` throws once per queued toggle in one go. |

## Does my change touch it?

The model was last confirmed to describe the code at commit **`854f47c`**. Covered code:

| Lua | Model |
| --- | --- |
| `Feature.lua` `runs`, `settled` | `Runs`, `Settled` |
| `Feature.lua` `stop` | procedure `stop` |
| `Feature.lua` `start` | procedure `start` |
| `Feature.lua` `retryLater`, `reconcile` | procedure `reconcile` (the `retry := TRUE` line is `retryLater`) |
| `Feature.lua` `whenAllowed`, `converge` | procedures `whenAllowed`, `converge` |
| `Feature.lua` `EnableAll`, `SetEnabled`, `SetOption`, `Reset` | process `client`: `Load` and the `Loop` branches |
| `Feature.lua` `Own` | `owned := TRUE` in `start` (inactive, not armed) and `onSettings` (active, armed at once) |
| `Gate.lua` `Gate.When("protected")`, `drain`, `transition`, `OnChange` | procedures `gateWhen`, `transition` |
| `ActionButton.lua` `arm` | the `"arm1"`/`"arm0"` work in procedure `run` |
| `protected = true` in `features/weapons/Weapons.lua` and `features/lockpick/Lockpick.lua` | config `protected` in `run.sh` |

Run this to see what changed in the covered code since the sync commit:

```sh
git diff 854f47c -- shared/platform/Feature.lua shared/platform/Gate.lua shared/ui/widgets/ActionButton.lua
grep -rn 'protected = true\|ui.ActionButton' features
```

If either shows a change to the functions above, the model may no longer describe the code. Read the change against
the matching procedure before you trust a pass.

## Run it

```sh
tools/verify/registry/run.sh            # the real code: about 90 s
tools/verify/registry/run.sh --mutants  # proves each property still catches a broken variant
```

The first run downloads `tla2tools.jar` v1.7.4 into `~/.cache/rogueui-verify`, checks its SHA-256, and needs Java 11
or later (`brew install openjdk`). Each property runs on its own, so one finding does not hide the rest:

- `PASS`: no reachable state breaks it within the bound.
- `VIOLATED`: TLC found an order of events that breaks it. The trace is in `tools/verify/registry/traces/`
  (gitignored).
- `ERROR`: the model does not parse or TLC did not finish. Fix the model.

The script exits 0 when every check passes or fails only as a known finding below. With `--mutants` every line must
read `CAUGHT`. A `MISSED` line means the property no longer guards that break: fix the model, not the mutant.

Read every result, pass or violation, with the pstack `/statechart` skill on `tools/verify/registry/FeatureRegistry.tla`. A
violation becomes its shortest path in plain words. A pass becomes a chart of how a feature moves between states.
Constants for it are in the `printf` line of `run.sh`.

## A real bug or a modelling error?

Take each step of the violating trace and find the Lua it stands for, using the coverage table. If every step can
happen in the Lua in that order, the bug is real: report it with the steps in the code's words. Do not weaken the
property, the bound or the model until it passes, and do not change product code unless the owner asks. If a step
cannot happen in the Lua, for example the model lets something run in combat that the code holds at the gate, the
model is wrong: fix the model so that it matches the code, and say so.

## When the change is intended

1. Change the matching procedure in `FeatureRegistry.tla` so it does what the new Lua does, line for line, and name
   the Lua in its comment. One Lua event handler stays one step of the `client` process.
2. A new promise gets a new `INVARIANT` in the `define` block, its sentence and harm in the table above, and a line
   in the `for inv in` list in `run.sh`.
3. Run `run.sh` and `run.sh --mutants`. A new property also gets a mutant in `run.sh` and in the model (a `Mutant`
   check next to the line it breaks) that it must catch.
4. Only after you have confirmed the model describes the covered code at the new commit, move the sync commit above
   to that commit and update the coverage table.

## Known findings

- **`OneStepPerDrain` fails for a protected feature.** Trace: a `/reload` in combat queues the feature's reconcile,
  the player toggles it in the settings in combat so a second reconcile queues, combat ends, the first reconcile's
  `OnEnable` throws (`stop` cleans up, `retryLater` subscribes), and the second queued reconcile at once runs
  `OnEnable` again, which throws again. The contract in `docs/ARCHITECTURE.md` ("после боя реестр сделает не больше
  одного шага"; retry "после следующего события шлюза") is broken. The harm is small: one extra error per extra queued
  toggle while `OnEnable` is broken. Reported to the owner on 2026-12-19; product code unchanged. When it is fixed,
  remove it from `KNOWN` in `run.sh` and from this list.

## Assumptions and scope

- **Only protected features may own an ActionButton.** Nothing in the code enforces it. With `Protected = FALSE` and
  `HasButton = TRUE` (a plain feature that makes a button), `ButtonDeadWhenStopped` fails: the player turns the
  feature off in combat, `stop` runs at once, the button's disarm waits at the gate, and the button keeps its
  attributes until combat ends. Today only weapons and lockpick make ActionButtons, and both are protected. Check
  `grep -rn 'ui.ActionButton' features` whenever a feature starts making one.
- **Bound:** at most 3 toggles, 1 settings change, 2 combats, 2 gate events and 2 thrown `OnEnable`/`OnDisable`
  calls per behavior, from every start state (in or out of combat, rogue or not, wanted on or off). A pass covers
  that bound, not every longer history.
- **One feature at a time.** Features share only the gate queue, which keeps its order. Interference between two
  features' callbacks is not modelled.
- **Left out:** `OnSettings` that throws (it changes no registry flag), the `auraFrames` and `auraRead` gate needs,
  attribute values (only whether the button carries them), and what a feature's own code does inside
  `OnEnable`/`OnDisable`. The model checks the registry and the gate, not each feature.
