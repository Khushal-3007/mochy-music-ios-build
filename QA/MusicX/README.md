# Music X iterative QA

The app is Music X, installed under its existing bundle identifier so existing music data is preserved. Ten cycles are required. Each cycle uses independent design and adversarial testing review, developer fixes, a GitHub iOS build, actual simulator interactions and screenshots. No reviewer may invent observations or award runtime verification from code inspection. The tester must identify actionable shortcomings even when tests pass and must report failures truthfully.

The broad smoke test visits Home, Mixes, Now Playing, Lyrics, Queue, Library, Playlists, Search and Profile/Audio Lab. More focused cases cover specific features as the work progresses. The smoke test is not proof of every hardware or live-provider feature.

| Cycle | Focus | Status |
|---|---|---|
| 01 | Branding, first launch, native navigation, Home | In progress |
| 02 | Search and discovery behavior | Pending |
| 03 | Library, playlists, imports, downloads | Pending |
| 04 | Playback controls, queue, mini-player | Pending |
| 05 | Lyrics and timeline interaction | Pending |
| 06 | Alternate player styles and gestures | Pending |
| 07 | Profile, settings, Audio Lab | Pending |
| 08 | Persistence, offline/error states, accessibility | Pending |
| 09 | Cross-screen transitions, motion, consistency | Pending |
| 10 | End-to-end regression and final delivery | Pending |

Capture paths and reports are added after real runs. Provider/account/device coverage must remain explicitly unverified if it cannot be exercised.
