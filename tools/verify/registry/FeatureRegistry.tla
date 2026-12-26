--------------------------- MODULE FeatureRegistry ---------------------------
(* A model of how Ultimate Rogue UI's feature registry starts and stops one feature while the player toggles it, combat starts
   and ends, OnEnable and OnDisable fail, and the gate drains its queue. Every procedure below names the Lua it stands
   for. The client runs addon Lua on one thread and each event handler runs to the end before the next event, so the
   model is one process: the environment picks the next event only at the top of its loop ("Idle"), and everything a
   handler calls runs inside that step.

   Covered code (see .claude/skills/verify-feature-registry/SKILL.md for the sync commit):
     shared/platform/Feature.lua   runs, settled, stop, start, retryLater, reconcile, whenAllowed, converge,
                                   EnableAll, SetEnabled, SetOption, Own
     shared/platform/Gate.lua      Gate.When("protected"), drain, transition, OnChange
     shared/ui/widgets/ActionButton.lua   arm (the part a feature owns through Own)
   Left out: OnSettings failures (they change no registry flag), the auraFrames/auraRead needs (no registry work waits
   on them), Reset (SetEnabled to the default plus OnSettings, both modelled), several features (each feature's flags
   are its own; they share only the gate queue, whose order the model keeps). *)
EXTENDS Naturals, Sequences, TLC

CONSTANTS
    Protected,      \* spec.protected: weapons and lockpick are TRUE, every other feature FALSE
    HasButton,      \* the feature makes an ActionButton in OnEnable or OnSettings (weapons, lockpick)
    MaxToggles,     \* bounds on the environment, so TLC sees every order of a few events
    MaxSettings,
    MaxCombats,
    MaxGateEvents,
    MaxFailures,    \* how many times OnEnable or OnDisable may throw in one behavior
    Mutant          \* "none" for the real code; otherwise a broken variant, see run.sh --mutants

(* --algorithm Registry {
variables
    \* The client: InCombatLockdown(), and what app/Init.lua passed to EnableAll (UnitClass is ROGUE).
    combat \in BOOLEAN,
    awake \in BOOLEAN,
    \* feature.db.enabled, the player's wish, as saved in UltimateRogueUIDB.
    wish \in BOOLEAN,
    \* feature.active, feature.dirty, feature.retry ~= nil.
    active = FALSE,
    dirty = FALSE,
    retry = FALSE,
    \* The ActionButton exists and is in feature.parts; armed[button] in ActionButton.lua, which is also whether the
    \* button carries its attributes (arm sets armed and the attributes in one gate call).
    owned = FALSE,
    armed = FALSE,
    \* Gate.lua's queue of work waiting for "protected": "reconcile", "settings", "arm1" or "arm0".
    queue = <<>>,
    \* transition(): the work it took to drain, whether the retry subscription was there when it began, and whether it
    \* is draining now.
    pending = <<>>,
    heard = FALSE,
    draining = FALSE,
    \* Counters that bound the environment.
    toggles = 0, settingsCalls = 0, combats = 0, gateEvents = 0, failures = 0,
    \* Observations the invariants read: how many reconciles did work in the current drain, and flags that latch when
    \* a promise is broken.
    steps = 0,
    ranInCombat = FALSE,
    startedOverLeftovers = FALSE,
    startedAsleep = FALSE;

define {
    \* Feature.lua runs(feature) and settled(feature).
    Runs == awake /\ wish
    Settled == IF Runs THEN active ELSE ~dirty
    Idle == pc["client"] = "Loop"
    InQueue(op) == \E i \in 1..Len(queue) : queue[i] = op

    \* A protected feature's OnEnable, OnDisable and OnSettings never run in combat (contract: "Все три вызова ждут
    \* в шлюзе потребность protected" for protected = true). Harm: a protected feature moves secure buttons in combat,
    \* and the client blocks it (ADDON_ACTION_BLOCKED).
    ProtectedNeverInCombat == Protected => ~ranInCombat

    \* OnEnable never runs over what an earlier OnEnable left behind: a failed OnDisable is retried first. Harm: a
    \* second set of widgets and event subscriptions on top of the first.
    NoStartOverLeftovers == ~startedOverLeftovers

    \* No feature starts on a class Ultimate Rogue UI is not for.
    NoStartAsleep == ~startedAsleep

    \* Between events, a button carries attributes only while its feature is active (contract: "Пока фича выключена
    \* или её OnEnable упал, на кнопке нет ни одного атрибута"). Harm: /click or a key binding presses a hidden
    \* button of a stopped feature and uses an item.
    ButtonDeadWhenStopped == Idle => (armed => active)

    \* Between events, a feature that is not where the player wants it has something on the way to fix it: a retry
    \* subscribed for the gate's next event, or its reconcile queued until combat ends. Harm: a feature stuck off or
    \* half started until the next /reload.
    NeverStuck == Idle => (Settled \/ retry \/ (combat /\ InQueue("reconcile")))

    \* However many times the player toggled a feature in combat, the drain after combat does at most one step for it
    \* (contract: "после боя реестр сделает не больше одного шага: OnEnable или OnDisable"), and a failed OnEnable is
    \* tried again only after the gate's next event, not at once (retryLater: "once per feature however many tries
    \* failed before it"). Harm: a broken OnEnable throws once per queued toggle in one go.
    OneStepPerDrain == steps <= 1
}

\* Gate.lua run of one piece of queued work, or of work Gate.When runs at once.
procedure run(op) {
R0: if (op = "reconcile") {
        call reconcile();
        return;
    } else if (op = "settings") {
        call onSettings();
        return;
    } else {
        \* ActionButton.lua arm(button, on): armed[button] = on and every attribute set or cleared.
        armed := (op = "arm1");
        return;
    };
}

\* Gate.When("protected", fn): fn now out of combat, else queued in order.
procedure gateWhen(gop) {
G0: if (~combat) {
        call run(gop);
        return;
    } else {
        queue := Append(queue, gop);
        return;
    };
}

\* Feature.lua whenAllowed: a protected feature's work goes through the gate, the rest runs now.
procedure whenAllowed(wop) {
W0: if (Protected /\ Mutant # "protected-runs-in-combat") {
        call gateWhen(wop);
        return;
    } else {
        call run(wop);
        return;
    };
}

\* Feature.lua stop: active = false, every part disarmed, then OnDisable; dirty clears only if OnDisable got to the end.
procedure stop() {
S0: active := FALSE;
    if (owned /\ Mutant # "stop-keeps-button-armed") {
        call gateWhen("arm0");
    };
S1: if (combat) { ranInCombat := TRUE };
    either {
        dirty := FALSE;
    } or {
        await failures < MaxFailures;
        failures := failures + 1;
    };
    return;
}

\* Feature.lua start: dirty = true, OnEnable, then active and every part armed; a failed OnEnable is stopped at once.
\* OnEnable may make the ActionButton: Own adds it to the parts and, the feature not yet active, does not arm it.
procedure start() {
T0: if (dirty) { startedOverLeftovers := TRUE };
    if (~awake) { startedAsleep := TRUE };
    if (combat) { ranInCombat := TRUE };
    dirty := TRUE;
    if (HasButton) {
        either { owned := TRUE } or { skip };
    };
T1: either {
        active := TRUE;
        if (owned) {
            call gateWhen("arm1");
        };
    } or {
        await failures < MaxFailures;
        failures := failures + 1;
        call stop();
    };
T2: return;
}

\* Feature.lua reconcile: a failed cleanup is retried before a new start; still unsettled, retry after the gate's next
\* event (retryLater subscribes once).
procedure reconcile() {
C0: if (~Settled) {
        if (draining) { steps := steps + 1 };
        if (dirty) {
            call stop();
        };
C1:     if (Runs /\ (~dirty \/ Mutant = "start-over-leftovers")) {
            call start();
        };
C2:     if (~Settled /\ Mutant # "no-retry") { retry := TRUE };
    };
C3: return;
}

\* Feature.lua SetOption's work: OnSettings only on an active feature. OnSettings may make the ActionButton, and Own on
\* an active feature arms it at once.
procedure onSettings() {
O0: if (active) {
        if (combat) { ranInCombat := TRUE };
        if (HasButton /\ ~owned) {
            either {
                owned := TRUE;
                call gateWhen("arm1");
            } or { skip };
        };
    };
O1: return;
}

\* Feature.lua converge.
procedure converge() {
V0: call whenAllowed("reconcile");
    return;
}

\* Gate.lua transition: the subscribers there when it began, then drain the queue in order, then call those
\* subscribers. A subscription made meanwhile first hears the next event. The only subscriber is the retry, whose
\* callback stops itself and converges.
procedure transition() {
X0: heard := retry;
    draining := TRUE;
    steps := 0;
    pending := queue;
    queue := <<>>;
X1: while (pending # <<>>) {
        if (~combat) {
            with (next = Head(pending)) {
                pending := Tail(pending);
                call run(next);
            };
        } else {
            queue := Append(queue, Head(pending));
            pending := Tail(pending);
        };
    };
X2: draining := FALSE;
    if (heard /\ retry) {
        retry := FALSE;
        call converge();
    };
X3: return;
}

\* The client and the player. app/Init.lua: EnableAll converges every feature on ADDON_LOADED, in combat too after a
\* /reload mid-fight. Then any order of: SetEnabled, SetOption, entering combat, PLAYER_REGEN_ENABLED, and the gate's
\* other events (PLAYER_ENTERING_WORLD, ADDON_RESTRICTION_STATE_CHANGED), which may come in combat.
fair process (client = "client") {
Load:
    call converge();
Loop:
    while (TRUE) {
        either {
            await toggles < MaxToggles;
            toggles := toggles + 1;
            with (v \in BOOLEAN) { wish := v };
            call converge();
        } or {
            await settingsCalls < MaxSettings;
            settingsCalls := settingsCalls + 1;
            call whenAllowed("settings");
        } or {
            await ~combat /\ combats < MaxCombats;
            combats := combats + 1;
            combat := TRUE;
        } or {
            await combat;
            combat := FALSE;
            call transition();
        } or {
            await gateEvents < MaxGateEvents;
            gateEvents := gateEvents + 1;
            call transition();
        };
    };
}
} *)
==============================================================================
