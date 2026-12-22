# Music X iterative QA

The app is Music X, installed under its existing bundle identifier so existing music data is preserved. Ten cycles are required. Each cycle uses independent design and adversarial testing review, developer fixes, a GitHub iOS build, actual simulator interactions and screenshots. No reviewer may invent observations or award runtime verification from code inspection. The tester must identify actionable shortcomings even when tests pass and must report failures truthfully.

The broad smoke test visits Home, Mixes, Now Playing, Lyrics, Queue, Library, Playlists, Search and Profile/Audio Lab. More focused cases cover specific features as the work progresses. The smoke test is not proof of every hardware or live-provider feature.

| Cycle | Focus | Status |
|---|---|---|
| 01 | Branding, first launch, native navigation, Home | Smoke passed, independent criticism remains |
| 02 | Search and discovery behavior | Smoke passed, one unscoped assertion failed; visual Search recovery recorded |
| 03 | Library, playlists, imports, downloads | Three simulator tests passed |
| 04 | Playback controls, queue, mini-player | Two simulator tests passed |
| 05 | Lyrics and timeline interaction | Candidate in CI |
| 06 | Alternate player styles and gestures | Candidate in CI |
| 07 | Profile, settings, Audio Lab | Candidate in CI |
| 08 | Persistence, offline/error states, accessibility | Candidate in CI |
| 09 | Cross-screen transitions, motion, consistency | Pending |
| 10 | End-to-end regression and final delivery | Pending |

Capture paths and reports are added after real runs. Provider/account/device coverage must remain explicitly unverified if it cannot be exercised.

## Cycle artifacts

| Cycle | Commit | Run | IPA SHA-256 | Actual screenshots |
|---|---|---|---|---|
| 01 | b216f62 | [50655097691](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50655097691) | d98fe28fdec3cea56e7da6f67a53b2ce69d087fcce0437c47df2c34fa7067c52 | Downloads/MusicX-QA/cycle-01/screenshots.jpg |
| 02 | 20159fb | [50655573747](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50655573747) | 44e9f5a74dd4063925ff237dc44a555842f8b55e019cb67419e3ef9116cb6cb6 | Downloads/MusicX-QA/cycle-02/screenshots.jpg |
| 03 | cec9afd | [50757455451](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50757455451) | 25b4b8d50751f394a2fc90fd22f8980d7254567a5595a266fdcf0daa0064b34c | Downloads/MusicX-QA/cycle-03/screenshots.jpg |
| 04 | c88983f | [50758369221](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50758369221) | fb569ab36484a0550ffc9e4114d253848a9a8e13b678eeb80d558965af9f6df5 | Downloads/MusicX-QA/cycle-04/screenshots.jpg |
| 05 | 5cab080 | [51012734200](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51012734200) | Pending | Pending |
| 06 | a67a528 | [51014771107](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51014771107) | Pending | Pending |
| 07 | d391534 | [51014778471](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51014778471) | Pending | Pending |
| 08 | 9e20572 | [51014855075](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/51014855075) | Pending | Pending |
