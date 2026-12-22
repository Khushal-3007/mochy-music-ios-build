# Cycles 05, 08 and 09 · Independent post-build review

## 05 — Lyrics and timing

[Run 51012734200](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51012734200), candidate `5cab080`. Broad smoke passed; focused lyrics test failed at the elapsed accessibility assertion. Reviewed the 13-image [contact sheet](C:/Users/Khushal/Downloads/MusicX-QA/cycle-05/screenshots.jpg).

- Timed lyrics capture shows the 60-second fixture at `0:00`, with Start together emphasized, subsequent lines blurred and next-track card present. The intended line-tap assertion expects `0:04`, but the focused test stops before its seek and offset captures. Cycle 10 must assert real elapsed position and active lyric after tapping, as well as offset change/reset. No synchronization success established.
- The broad smoke shows a distinct no-lyrics state, shared progress line and accessible hide/show affordance. Plain lyric fixture appears in Library but has no rendered lyric capture. Verify plain-text view, manual following, remote failure/retry and interrupted scrubbing separately.

## 08 — Paused restoration and recovery

[Run 51014855075](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51014855075), candidate `9e20572`. Broad smoke passed; focused restore test failed on the stored title comparison. Reviewed 15 [captures](C:/Users/Khushal/Downloads/MusicX-QA/cycle-08/screenshots.jpg).

- The test samples title before its conditional pause; both pre-relaunch and restored captures visibly show Home audio 2, while the former still shows pause icons and the latter Play. This suggests a sampling/settling race but cannot establish exact saved occurrence or position. Cycle 10 should wait for a confirmed paused state, record actual stable title/occurrence and position, relaunch and compare all three.
- Queue is now expanded, displaying current, four upcoming and one earlier track, with a distinct paused-current symbol. Library correctly shows singular `1 song`. Profile separates listening (2 songs) from saved (6), and Audio Lab visibly switches the 1×/1.5× selection while honestly labeling unavailable audio processing. The screenshots do not establish real rate change, storage failure recovery or interruption behavior.

## 09 — Cross-screen motion and navigation

[Run 51015372201](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51015372201), candidate `fe10683`. Both broad smoke and `testUntagCardScroll` passed. Reviewed all 13 exported [screenshots](C:/Users/Khushal/Downloads/MusicX-QA/cycle-09/screenshots.jpg); the card-scroll test exported no matching attachments.

- Mixes now explicitly labels its collection header `Mix: Home audio 1`. Profile and Audio Lab show a dark mini-player with light transport symbols; the selected native Home tab is visibly brighter. Expanded queue remains usable and Search editing hides the floating chrome while the keyboard is shown.
- At rest the mini-player still overlays deck and Search content, and Profile's lower card is partly covered. This can be intentional floating chrome; actual last-row scroll/tap and accessibility reachability remain unproven. Recheck rapid drag/deactivation, rotation, larger type and bottom clearance at the intended viewport. The passing card scroll test establishes the tested deck motion case only.

**Verdict:** cycle 09 passed its selected suite; cycles 05 and 08 retain focused failures. Require cycle 10 regression evidence before closing either failure. Physical-device playback, live provider delivery, VoiceOver and interruption recovery remain unverified by these runs.
