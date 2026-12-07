# Video frontend rebuild

The build target in `project.yml` lists the retained backend files individually and compiles all native views from `Rebuild/`. The older frontend remains available in Git and does not enter the target. The app's icon and launch mark retain Mochy branding. The video is the frontend reference, and its Devify mark and private profile data were not used as assets.

The Android video timeline and earlier port remain documented in `VIDEO_PARITY.md`. Its historical screenshots and status do not verify this new frontend.

| Video interval | New implementation | Status and evidence needed |
| --- | --- | --- |
| 00:02–00:14 | `RecordingApp.swift`, `RecordingHome.swift` | Implemented. Compare launch reveal, annual artwork card and catalog loading under the same data. The brand marks differ. |
| 00:14–01:12 | `RecordingHome.swift` | Implemented for scrolling title, history-derived rails, resumed track and playable Random plays. Pending for the full shelf order, Speed Dial, Liked tile and exact reel motion. |
| 01:12–04:06 | `RecordingPlayer.swift`, `RecordingLyricsPage.swift` | Implemented for Flagship, Cover and Turntable treatments, seeking, transport, queue, timed lyrics and basic style switching. The lyrics page carries the Android geometry: 60pt header cover at 36pt, 32pt/40pt type, bold resting and extra bold sung, the 1.06 zoom on the sung line, 0.50/0.24/0.38 resting alphas, 0/5/12pt blur by distance, 44pt line inset, the readings slot under each line, a right-edge position indicator, the options and like pair above the seek bar, and the next-song card. Pending for the bilingual reading under each line (the backend has no romanizer or translation provider), the remaining player layouts, orientation-specific frames, matched lyrics gestures, and the detailed transport menu. |
| 04:06–04:48 | `RecordingBrowse.swift` | Implemented for real search, suggestions and mood navigation, library collections, playlist creation and file import. Pending for the matched dataset, alphabetical scrub and exact loading transitions. |
| 04:48–06:41 | `RecordingBrowse.swift`, `RecordingRecap.swift` | Implemented for scratch reveal and a five-stage recap driven by actual history. Pending for profile expansion, all story scenes, exact scanner motion, receipt and sharing layout. |
| 06:41–10:46 | `RecordingBrowse.swift` | Basic profile and playback preferences are implemented. The recorded Audio Lab, player settings, FX, DSP, quality screens and DAC states remain Pending. |

The new simulator suite uses a launch fixture for Home and exercises tab changes and playlist persistence. Fixture data proves control wiring only. Device installation requires the user's AltStore Classic signature.
