# Cycle 05 · Lyrics verification protocol

**Preserve approved lyrics design.** User approved the previous lyric layout, bilingual rendering and blur/glow stages. Actual recent capture evidence is Cycle1/Cycle2 05 No lyrics available. Those screenshots only cover fallback. Historical UI acceptance is useful context and cannot certify the current build's sync or physics. Preserve typography, original/phonetic text order, animation style, spacing, background and transport visual direction while addressing interactions and truthful status.

## Source and fixture constraints

- Rebuild/RecordingLyricsPage.swift list currently scrolls to active line on every change, each lyric is a button with seek and the list has an immersive tap recognizer. Source raises manual drag/auto-follow arbitration and tap handling risks. Validate actual gestures rather than replacing approved styling.
- Rebuild/RecordingLyricsPage.swift upNext simply looks at index+1 in c88983f; repeat-one/all, shuffle and unknown radio-tail need truthful state. Next song card opens queue.
- Rebuild/RecordingLyricsPage.swift seekLine in c88983f uses max(1,duration), 22pt hit area and no current-occurrence guard. Full-player seek improvements in cycle4 need lyric-specific parity.
- Mochy/Models.swift Lyrics.activeIndex(at:) performs sorted timestamp lookup, handles position before first line, line/word timestamps, and offset parsing. Preserve parser/model regression suite.
- Existing DEBUG RecordingPlaybackFixture.zindaLRC has lines through 39 sec but the generated file is 28 sec long with catalog duration 210. This is suitable for certain historical screenshot states only. Do not use it to certify all lyric boundaries or actual duration. Generate meaningful local test audio long enough to cover every stamped line, known timestamps and repeated line identities; ensure no online provider dependency. Existing fixture with 0s and 2s lines can supplement. Use only isolated simulator fixtures.

## Acceptance protocol

| State/action | Actual assertion and evidence |
|---|---|
| Open timed view | Start known local audio, open lyrics normally, assert title and identifiable selected line according to elapsed. Capture introduction before first timestamp, active line and next/past styles. Advance audio and poll actual elapsed crossing expected timestamp. |
| Seek a later line | Pause track, tap a line with unique control ID or exact real coordinate. Assert actual elapsed near expected timestamp plus offset, active line updates, and paused intent remains. Verify repeated line identity by timestamp ID rather than matching text. Capture before and after. |
| Manual reading | Scroll away while playing; cross one known line boundary and assert viewport is retained while user reads. Tap follow control, current line becomes visible. Ensure scroll still dismisses or preserves controls according to approved interaction. Test tap-to-immersive intentionally, line tap must not accidentally hide transport. |
| Timeline | Seek to zero, center, end with drag, assert actual elapsed, valid range and active line. While duration unknown make range non-actionable. Track changes mid-drag must never apply stale seek; test using short local track boundary. |
| Offset | Verify signed displayed state +0.25 / -0.25 / Reset. Test expected timestamp shifted in correct direction, persist track A setting across B and relaunch. B has separate default. Preserve parser LRC offset in expected timing independently of UI offset. |
| Raw and missing | Provide known untimed multiline lyrics, no fake active sync or tap-to-seek. Missing local lyrics clear status. Controlled fetch failure exposes honest Retry; retry success and switching delayed A→B must keep B lyrics. |
| Bilingual | Use deterministic Hindi script plus known Romanized output from actual app, assert both visible with existing typography; no automated visual approval from code alone. Replay active/next styles and reduced-motion behavior. |
| Queue | Repeat-one should communicate repeat truth, repeat-all wraps at end, shuffle cannot promise a specific next title unless scheduler guarantees it. Verify queue-card tap opens actual queue. Track transition replaces lyrics and offset. |

At least one synced/local deterministic test and one manual read/seek/offset interaction test are needed in addition to whole-app smoke. Timing of actual recorded vocals vs live-provider lyrics and hardware output remains unverified without a real live playback check. Use model timing checks for parsing and line selection, simulator for controls and audio engine state, device for real audio/route evaluation.

**Verdict: changes required until real timing and interactions are captured.**
