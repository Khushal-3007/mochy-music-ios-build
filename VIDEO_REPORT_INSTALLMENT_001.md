# Mochy recording audit
## Installment 1 · Reference and launch, 00:00–00:06.642

The acceptance reference is `D:/Codex/Mochy/compressed.mp4`. The container lasts 646.630625 seconds and the picture is 576 × 1296. The video has 30,410 decoded frames with variable presentation intervals. Its SHA-256 is `ED8A9F8C79446136D300A3714BFD6D189512A529455EE38D3D8464E723E567C6`. The last indexed frame starts at 646.598452 seconds. All times in this installment use presentation timestamps from the compressed recording. An audio stream exists. The observations below refer to the picture.

The requested report target is 10,000,000 words in installments. This installment starts the record. The complete frame index is a separate local evidence file. A frame index accounts for every decoded image and does not by itself establish that every visual detail has been independently reviewed.

### Evidence and method

- `outputs/mochy-compressed-analysis/frame-index.csv` lists every decoded frame by zero-based number, timestamp, keyframe flag, and picture type.
- `outputs/mochy-compressed-analysis/opening-frame-measurements.csv` covers all 181 decoded pictures before 8.0 seconds. It measures luminance in the center, upper chrome, and lower chrome. Measurements locate visual boundaries and sampled images identify what those changes mean.
- `outputs/mochy-compressed-analysis/opening.png` shows a four-sample-per-second review of opening context. Samples on that regular grid may display the same underlying picture during a long held frame.
- `outputs/mochy-compressed-analysis/splash-full.png` is the full-resolution settled frame sampled at 4 seconds. Its central crop provides the confirmed Devify symbol. System status, touch indicators, recording overlay, and bottom gesture line are outside the crop.
- A ten-frame overview through Video Understanding reviewed the launcher, Home randomizer, Turntable, a sideways player, search with keyboard, recap, profile, room/audio controls, spatial controls, and transitions. The existing VIDEO_PARITY.md provides a provisional chronological scene map. Later installments will check its boundaries against this file.

### Opening sequence

**00:00–approximately 00:02.45 · Android launcher.** The video starts in an Android app grid. There is an OS status area and a recorder timer. A vertical movement repositions the grid and reveals the Devify icon before the app opens. That movement belongs to the host launcher. The app requirement is that the corresponding iOS Home Screen tap reaches the branded launch surface. The first stage covers what appears after launching. The existing iOS Home Screen icon is a separate decision from the splash.

**Approximately 00:02.45–00:02.52 · Handoff.** The Android grid gives way to a rounded dark surface. Around frames 99–101, or 2.479056–2.516905 seconds, the center becomes bright as the upper and lower samples darken. The contacts show the bright center becoming the app emblem. Those threshold changes describe displayed pixels. They do not establish the internal duration of the transition or which Android callback triggered it. On iOS, the OS supplies the initial launch handoff and its timing can depend on cold versus warm launch.

**Approximately 00:02.52–00:06.64 · Settled splash.** The image is a near-black field with a centered silver-white symbol. The emblem combines a broad stylized D, a play triangle in its interior, and a diagonal sweeping edge. The grayscale shading changes across the symbol. There is no text button, progress bar, or app copy on the splash. Recorder overlays remain outside the app-controlled composition. At 4 seconds the center-region luminance boundary above level 24 spans roughly 264 × 252 pixels in the 576 × 1296 reference. This measures about 46% of the reference width. The screenshot shows a quiet hold on the same mark. It does not establish that the production app requires a fixed four-second delay.

**00:06.642357 · First Home handoff cue.** Frame 167 drops the bright central signature and gains lower chrome. The follow-up shot shows a dark Home surface, upper-left mark, upper-right circular profile image, and lower navigation capsule before the main content resolves. This is the next stage. It needs separate checks for the moment chrome appears, the active Home tab, the loading content, and interactions after the surface becomes stable.

### First iOS stage

The native launch image now uses the approved Devify mark cropped from the supplied settled frame. The crop has a square 272-pixel field, centered horizontally on the Android reference, and is rendered as a 184-point launch image. The original Mochy asset remains in the project. The target uses its existing launch background and the OS-controlled handoff. No timed delay was added. No Android implementation source was consulted for this stage. The current iOS lyrics design remains outside the rebuild scope.

**Acceptance checks.** Cold-launch on the iPhone simulator, visually locate the mark around the center, compare its relative width and gray shading with the settled reference, and observe the transition into usable Home. Record timing from the first visible native frame and keep OS-dependent timing separate from a deliberate application delay. Build evidence is tracked in [run 48900022908](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48900022908). Stage two requires the user's approval of stage one.

### Queue for later installments

1. First Home chrome, loading, populated hero, avatar and navbar.
2. Home scroll, listening history and recommendation rails, carousel, and Random plays.
3. Mini-player expansion, Flagship controls, transport, and player layout selector. Use the existing iOS lyrics design.
4. Turntable, Full View, iPod, Bedside, Cover, and return to Home.
5. Search keyboard, suggestions, filtering, loading, results, and player handoff.
6. Library lists, filters, fast scroll, and playlists.
7. Profile card, scratch interaction, recap scenes, receipt, and navigation back to Settings.
8. Audio Lab, EQ, effects and 3D room, mixer, output, quality, transitions, and DAC. Match visibly demonstrated controls and verify audio consequences independently where possible.

A one-second luminance comparison against the previous 646.636300-second reference produced 647 sample pairs. On 8-bit luma the median mean absolute difference was 0.456 and the 95th percentile was 8.232. The largest pair difference was 30.656 at sample index 28. This supports using the previous scene map for navigation and checking timings and visuals against the new recording. The per-sample results are in outputs/mochy-compressed-analysis/prior-reference-luminance-comparison.csv.

### Stage-one verification

The iPhone simulator recording shows the silver mark centered on black and then fading into Home. The footage has a substantially longer held splash than the Android reference under this CI invocation. The workflows, startup paths, and devices differ, so these timestamps do not establish release-device timing. The launch and Home smoke test step passed. The physical iPhone launch is still awaiting review. [iOS recording](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48900022908/artifacts/16584203263)

The unsigned device IPA is build commit c6d708279794bd0a2b914e1c7342b543d93e409b. Its verified SHA-256 is 0f225987baab7ff91d1661ea91d2dc03ca52d57d78888d7ba89b1df2898e7885. The verified IPA is in Downloads, and the workflow artifact includes the matching 85-file source archive. [Build artifact](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48900022908/artifacts/16584362085)

### Physical iPhone feedback and splash revision

The submitted 7.455-second iPhone clip shows the Mochy icon darkening in the folder around 4.100 seconds, followed by a Home skeleton at 4.350 seconds and populated artwork by 5.100 seconds. The Devify mark is missing from the visible launch. This supersedes the earlier simulator-only launch acceptance.

Commit aadb22be9e86388d6a2b2932c968cb252d09cbee adds an app-controlled splash above the existing shell. It holds the mark for 4.1 seconds once per running app instance, then uses a short fade or an immediate reveal with Reduce Motion. The focused simulator test requires the mark to appear and then disappear when Home becomes accessible. [Revised build and tests](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48904001648)

Run 48904001648 passed the focused test. Its simulator screenshots capture the in-app Devify mark and then Home. The unsigned device IPA in Downloads has verified SHA-256 32e6217337e9c8067053a7e606b6cc55bce47af30834a5a56bedf7e233185d85. The revised cold launch still needs to be checked on the physical iPhone. [Captured simulator evidence](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48904001648/artifacts/16585348261)
