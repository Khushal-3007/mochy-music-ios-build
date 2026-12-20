# Music X · Cycle 01 baseline

**Hold for changes and replay.** Source reviewed at f692842, with instrumentation at 7b6cfcf. [Simulator run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50654003635) pending at initial review. The [older 1f2a2d8 contact sheet](file:///C:/Users/Khushal/Downloads/MochyMusic-preview-1f2a2d8/QA.png) demonstrates a four-item navigation capsule, dark Home and retained Search query. It cannot establish current native four-tab placement (MusicTabHostController.items, with Profile reached separately), contrast, fit or hit testing. No current device pass.

## Findings and reproduction

Each finding below comes from source. Reproduce on the candidate before assigning a runtime verdict.

1. **High · Collection order.** Save three tracks from one album, like one, restart repeatedly, then compare the first song and queue sequence. VeloraGrid.data in Rebuild/Velora.swift constructs an unordered Set before grouping. Preserve ordered unique IDs and use a deterministic tie break for download-only entries. Reversal must leave each album's internal order stable.
2. **High · Misleading state.** Library → Manage → Cached. Compare one downloaded track against one streamed without download. Rebuild/RecordingBrowse.swift line 219 tests membership in downloads. Expose only genuinely cached playable media or label this view Downloads and keep caching open.
3. **Medium · Accessibility.** Enable VoiceOver, focus the featured cover on Home and activate it. VeloraHome uses onTapGesture on Sleeve at Rebuild/Velora.swift line 203 beside button actions. Confirm a single named, actionable route to the detail and separate Play action. Avoid duplicate announcements.
4. **Medium · Link feedback.** Send a malformed supported wrapper and then a valid HTTPS target. RecordingShell.open at Rebuild/RecordingApp.swift line 265 returns silently for malformed targets. Surface a dismissible error for invalid app links. Check ongoing playback survives rejection.

## Entry point replay plan

All routes remain pending. Rebuild/RecordingApp.swift defines MochyRebuildApp, RecordingShell.tabRoot, the Manage sheet and onOpenURL. Rebuild/NativeMusicTabBar.swift hosts the native controller. Verify selected state, safe areas, VoiceOver order, large text and mini-player clearance at each transition.

| Route | Source | Acceptance test |
| --- | --- | --- |
| Cold launch and Home | VeloraHome | Measure launch to actionable card. Exercise retry and refresh. Tap cover versus play. |
| Mixes directly and through Home or Library | VeloraDeck.step | Compare initial selection, swipe, previous, next, play and back. Verify duplicate titles retain identity. |
| Search | RecordingSearch | Type, clear, submit, change filter and return via another tab. Check keyboard dismissal and absence of stale results. |
| Library and Manage | VeloraGrid, RecordingBrowse.swift | Reverse, resize, find, empty result, clear, switch segments, import audio and reopen playlist after relaunch. |
| Profile | RecordingProfile, RecordingAudioLabView, RecordingSettingsView | Save then cancel edits. Reopen controls after relaunch. Measure audible EQ changes separately. |
| Mini-player and expanded playback | RecordingApp.swift, RecordingPlayer.swift lines 101–103 and 402–421 | Expand, scrub, seek from lyrics, jump and remove in queue, set and cancel timer, collapse and verify continuous playback. Exercise each style. |
| External launch | RecordingShell.open | Test missing target, direct audio and linked catalog track. Validate metadata and recovery. |

Use [Apple tab bar guidance](https://developer.apple.com/design/human-interface-guidelines/tab-bars) for the accessory and scroll review. Compare queue selection and continuation with [Apple Music queue behavior](https://support.apple.com/en-mt/guide/iphone/ipha4521ef7d/ios). These references guide tests and do not prove implementation. UITests/MochyUITests.swift testMusicXWholeAppSmoke uses VELORA_TEST, so a pass cannot validate live streaming.
