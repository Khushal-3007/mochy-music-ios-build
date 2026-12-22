# Cycles 07–09 · Independent static review

Reviewed candidate diffs against the existing cycle designs. Runtime verification remains pending.

## Cycle 07 · d391534 (feature changes a409a33)

Profile now derives listening from recorded history, reports sub-hour minutes, and separates saved collections. Audio Lab removes simulated audio processing controls and exposes persisted playback speed/current format.

- **P1:** `Player.speed.didSet` directly sets `engine.rate` whenever `wantsPlay` and an item exist. Cycle 08 preserves `wantsPlay` across interruption, so changing speed during interruption could resume audio outside the interruption contract. Gate rate changes on current active playback and interruption status; preserve preference independently.
- **P2:** Profile labels unique history tracks as `ALL TIME`, but `Player` truncates history to the newest 5,000 events. Use a truthful retained-history label or persist cumulative distinct IDs with a sensible migration policy.

Existing assertions exercise speed labels and removal of fake effect buttons; verify actual engine rate, preference relaunch, speed changes when paused/interrupted, and stats with unplayed saved songs and long history.

## Cycle 08 · 9e20572

Adds durable unreadable-library recovery, scoped alerts, paused queue restoration with finite position bounds, interruption status, and discovery failure handling.

- **P1:** `installRemoteCommands` still reports success synchronously for every action, even with an empty queue or unavailable duration. Make command enablement reflect real capability and reject unavailable actions (including invalid seek).
- **P2:** `retryCurrent()` invokes `loadCurrent` with its default `autoPlay: true`. Clarify retry intent and ensure dismissing/recovering an error after manual pause or an interruption never implicitly starts media; test the current-occurrence retry guard.

The focused relaunch test compares mini-player title and Play label only. Verify exact queue/occurrence, timestamp restoration (including malformed positions), corruption recovery without overwriting the file, independent concurrent alerts, recovery with existing queue, and actual interruption transitions. Physical audio routes remain unverified.

## Cycle 09 · fe10683

Adds cancellation/reconciliation for fan motion, scoped dock clearance and theme-sensitive native tab/mini-player treatment.

- **P1:** `VeloraDeck.settle` guards the initial call and observes deactivation, but the deferred loop/`finishSettling` validate mix/token or occurrence without explicitly validating current active state. Add an active-state guard before each deferred playback commit to prevent a navigation/expanded-player race.
- **P2:** `RecordingShell` still derives clearance with the fixed `24/96` mini-player offsets, regardless of expanded player or enlarged content. Validate measured bottom clearance across native tab sizes, Dynamic Type and dark profile; use measured visible mini-player height if fixed reserve clips or leaves needless scroll space.

No new targeted tests in the cycle 09 diff. Replay rapid swipe → tab change/expand/mix switch, drag cancellation and Reduce Motion; assert the track occurrence stays unchanged after deactivation. Scroll to and tap the last item on each root and pushed page, and verify keyboard/modal clearance and selected dark-tab contrast.
