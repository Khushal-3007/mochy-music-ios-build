# Cycle 05 · Independent static review of 5cab080

**Runtime pending.** Reviewed the actual candidate diff and the cycle 05 design. The implementation introduces signed lyric timing, explicit manual-follow restoration, an accessible immersive toggle, guarded per-track lyric loading/retry, truthful queue-mode captions, and a shared 44-point seek line for Flagship and Lyrics.

## Gaps to replay

- `testMusicXLyricsTiming` uses a controlled timed local fixture, taps line 1 and expects `0:04`, increments the offset and checks that its label contains `0.25`. It resets and captures again without asserting zero. Verify negative and positive offset effects on actual selected line, the initial 0-second line with positive offset, per-track storage and relaunch. A change in offset text alone does not establish synchronized lyrics.
- `RecordingLyricsPage` now detaches following on vertical drag, restores it on an explicit button, and separates blank-space tap from line taps. Exercise scroll across multiple lyric transitions while playing, Follow playback, line tap during detachment, and hidden-controls reveal. Confirm scrubbing and line taps do not trigger immersion. Verify interruption and track change mid-scrub in `RecordingSeekLine`.
- `RecordingPlayer.loadLyrics` uses a token, track ID and request revision guard, plus a 20-second presentation watchdog. The fixture bypasses remote lookup. Use a controlled delayed/failing provider to verify timeout, retry and late-response isolation, including track switches and cached/untimed/unavailable states. The watchdog changes presentation while the request can continue, so validate that a late response never overwrites a newer retry.
- The new queue card branches for repeat-one/all, shuffle, autoplay and exhaustion are source-backed but not asserted. Replay each against actual Player behavior and selected track.
- Verify VoiceOver line/seek actions, larger type, Reduce Motion and actual audio timeline in addition to screenshots. Preserve the approved lyric layout and translation ordering.

**Verdict:** implementation direction is sound; functional and visual verification still required.
