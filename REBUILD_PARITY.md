# Video frontend rebuild

The build target in `project.yml` lists the retained backend files individually and compiles all native views from `Rebuild/`. The older frontend remains available in Git and does not enter the target. The app's icon and launch mark retain Mochy branding. The video is the frontend reference, and its Devify mark and private profile data were not used as assets.

The Android video timeline and earlier port remain documented in `VIDEO_PARITY.md`. Its historical screenshots and status do not verify this new frontend.

| Video interval | New implementation | Status and evidence needed |
| --- | --- | --- |
| 00:02–00:14 | `RecordingApp.swift`, `RecordingHome.swift` | Implemented. Compare launch reveal, annual artwork card and catalog loading under the same data. The brand marks differ. |
| 00:14–01:12 | `RecordingHome.swift` | Implemented for scrolling title, history-derived rails, resumed track and playable Random plays. Pending for the full shelf order, Speed Dial, Liked tile and exact reel motion. |
| 01:12–04:06 | `RecordingPlayer.swift`, `RecordingLyricsPage.swift` | Implemented for Flagship, Cover and Turntable treatments, seeking, transport, queue, timed lyrics and basic style switching. The lyrics page carries the Android geometry: 60pt header cover at 36pt, 32pt/40pt type, bold resting and extra bold sung, the 1.06 zoom on the sung line, 0.50/0.24/0.38 resting alphas, 0/5/12pt blur by distance, 44pt line inset, the readings slot under each line, a right-edge position indicator, the options and like pair above the seek bar, and the next-song card. HindiRomanizer supplies the Devanagari and romanized line pair. Orientation-specific frames, matched lyrics gestures, translation/provider coverage, and the detailed transport menu remain open. |
| 04:06–04:48 | `RecordingBrowse.swift` | Implemented for real search, suggestions and mood navigation, library collections, playlist creation and file import. Pending for the matched dataset, alphabetical scrub and exact loading transitions. |
| 04:48–06:41 | `RecordingBrowse.swift`, `RecordingRecap.swift` | Implemented for scratch reveal and a five-stage recap driven by actual history. Pending for profile expansion, all story scenes, exact scanner motion, receipt and sharing layout. |
| 06:41–10:46 | `RecordingProfileView.swift` | Audio Lab and Settings surfaces expose controls. Runtime routing to EQ and FX sheets has simulator coverage. Audio processing, provider quality, transitions and DAC behavior still need evidence. |

The new simulator suite uses a launch fixture for Home and exercises tab changes and playlist persistence. Fixture data proves control wiring only. Device installation requires the user's AltStore Classic signature.

## Rebuild verification handoff

Build 3f6b8b4 exercised Library and Profile bottom clearance, Audio Lab navigation, style selection through Cover, the Full View controls toggle, and Search entry. Its scrub action was conditional, and its final Search swipe lacked a specific clearance assertion. A previous unfiltered run timed out at 18 minutes. All 12 test methods were dispatched at the same commit in three groups. [Previous focused run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48029662882) · [Home and playback](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48854739386) · [Screen reviews](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48854747187) · [Interaction flow](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48854754670)

Candidate 19f8720 generates a local profile code, keeps an existing code across launches, uses the configured display name with a Listener fallback, and displays recorded listening hours. The new interaction assertion requires the seek control and checks the displayed position after releasing the drag. Profile review relaunches the app and checks ID persistence. Physical installation and hardware checks remain open. [Candidate run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48854967555)

The three groups passed 4, 7, and 1 tests, all at baseline commit 3f6b8b4. Both focused tests on 19f8720 passed on iPhone 16 Pro, including the seek result and profile code after relaunch. The iOS Profile screenshot showed Listener and a locally generated ID. The 04:53 Android frame shows populated playlist and artist rails, a dotted background and a different scroll position. The iOS capture uses different listening data and leaves those visual differences open. [Candidate screenshots](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48854967555/artifacts/16562691378)

## Home QA follow-up for 1f2a2d8

[Run 50471443150](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50471443150) passed five simulator tests with zero failures. [17 captures](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50471443150/artifacts/17303590659) cover Speed Dial and Random playback, playlist creation and opening from Home, pinned heading across Search and back, All Songs H tap and filtering, and navigation with query retention. The inactive Home header is detached. A single filtered result now reads “1 song”. Imported genre grouping has a model check. Live metadata extraction needs device testing.

The pinned heading check does not establish exact scroll offset. Multi-letter dragging, artwork and reel motion, Profile dashboard, cache behavior, live integrations and physical iPhone testing remain open. Reviewer approval pending. The unsigned arm64 IPA SHA-256 is 9f837c2e40fdaa9bd9b08649e16ecac3a1a525ee3db124ebfd82da856dcd5100. All 85 source archive files matched the build commit.
