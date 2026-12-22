# Cycle 04 · Independent post-build review

**Build and focused simulator checks passed; further changes required.** Candidate `c88983f`, [run 50758369221](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50758369221). GitHub confirms arm64 compilation, IPA verification, launch/persistence simulator step and screenshot export succeeded. Local IPA SHA-256 matches its supplied checksum (`fb569ab36484a0550ffc9e4114d253848a9a8e13b678eeb80d558965af9f6df5`). Reviewed all 16 [iPhone 17 Pro captures](C:/Users/Khushal/Downloads/MusicX-QA/cycle-04/screenshots.jpg), with manifest groups for queue transport (4) and broad smoke (12).

## Observed improvements

- Now Playing replaces the large empty note background in cycle 03 with the appropriate green or blue generated fixture artwork. Related mini-player, lyrics and queue thumbnails retain the track's visual identity. Real provider artwork still requires independent verification.
- Focused captures show pause, distinct Now Playing/Playing next sections, Shuffle and Repeat controls, Edit mode with a reorder handle, and row selection moving the player from Home audio 1 to Home audio 2. The test asserts initial/current row selection, existence of the mode controls and changed player title following selection.
- Full-screen lyrics still accommodates the explicit unavailable state with transport visible. Broad coverage traverses Home, Mixes, mini-player, Now Playing, lyrics, queue, library, search, profile and Audio Lab.

## Remaining findings and acceptance

1. Queue current-row speaker waves remain visible after pausing. Use a distinct paused/selected representation. In the photographed compact sheet one upcoming row fits below controls; verify expand/scroll reachability and that drag editing can reach further rows.
2. Mixes captures 02/03 show a stale top label, Home audio 1, above the selected blue Home audio 2 sleeve and title. Bind the label and active artwork to the same intended selection, or give a distinct collection label if it identifies the collection.
3. Focused XCTest enters Edit mode without moving a row; it checks mode controls without toggling them. Assert actual move/remove and shuffle/repeat changes, active occurrence, pause/position continuity, duplicate track identity and persisted ordinal. Cover queue changes while the active track naturally advances.
4. Pause capture follows a conditional tap but the test does not measure elapsed-time freeze. Verify real fixture time on pause/resume/seek, delayed loading cancellation, automatic advance and queue exhaustion. Last items behind the floating mini-player need demonstrated scroll accessibility.
5. Library still shows `1 songs`. Fix singular/plural copy and retain the fixtures that exercise the count.

The live catalog/streaming probe was skipped. Screens and simulator assertions establish the tested selection and navigation states. Physical-device audio, interruption handling, live streaming, lock screen and hardware routes remain open.
