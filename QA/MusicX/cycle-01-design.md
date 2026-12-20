# Music X — Cycle 01 design review

Scope: brand, launch, Home discovery and native navigation. Source-backed design audit with historical visual evidence. Acceptance requires the current candidate's simulator result. Physical-device behavior remains pending.

## Evidence and references

- Source: 4ac02b6 plus the Music X brand update. Inspected Rebuild/RecordingApp.swift, Rebuild/NativeMusicTabBar.swift, Rebuild/Velora.swift, the broader entry points in Rebuild/RecordingBrowse.swift, Rebuild/RecordingProfileView.swift and Rebuild/RecordingPlayer.swift, and project.yml.
- Historical evidence: C:/Users/Khushal/Downloads/Velora-50598402405/QA.png is the actual simulator contact sheet from run 50598402405. It demonstrates live catalog art, Home rails, cover fan and albums. The brand and navigation shown are older. It reveals strong visual hierarchy in artwork but generic repeated sections, very small secondary text and equally prominent toolbar controls. It cannot verify the new UIKit tab bar.
- Independent critic's source audit: cycle-01-baseline.md.
- Apple describes tabs as navigation destinations, with system-managed Liquid Glass in new interfaces. [Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars), [Adopting Liquid Glass](https://developer.apple.com/documentation/TechnologyOverviews/adopting-liquid-glass).
- Apple Music connects Home recommendations to listening behavior and exposes recently played content. [Personalized recommendations](https://support.apple.com/guide/iphone/get-personalized-recommendations-iph2b1748696/27/ios/27).
- Apple's Search guidance describes browse categories, recent searches and catalog/library lookup. Spotify's Library guide describes collection filtering and searching. [Apple Music search](https://support.apple.com/en-ie/guide/iphone/iph4b506b24d/ios), [Spotify library](https://support.spotify.com/ws/article/your-library/).
- The interaction-designer and design-critic skills inform the review of touch targets, state restoration, meaningful motion, accessibility, typography and layout. These sources provide interaction patterns for an original product. They do not establish runtime behavior of Music X.

## Prioritized developer specification

| Priority | Source observation / inference | Change and acceptance |
| --- | --- | --- |
| P1 | MochyRebuildApp overlays a Devify launch mark for 700 ms. The renamed app may start with conflicting branding. VeloraHome shows a solitary spinner with an empty loading catalog. | Show a concise Music X identity through launch and Home. Keep upstream attribution and Devify acknowledgement as applicable. Retain a fast startup. Reserve card geometry via loading placeholders and an accessible loading announcement. Retain cached content during refresh. Check clean launch, existing-data launch, catalog failure/retry and refresh. |
| P1 | Home's artwork opens an item via gesture beside the featured title button (34 pt target). Play is separate but visually embedded in the artwork. | Give cover and title one coherent, accessible activation, with a separately named Play control and distinct hit regions. Use 44 pt action targets. Tap opens the selected mix without unexpected playback. Play starts that mix with loading and failure feedback. |
| P1 | The native dock is a transparent UIKit controller with Home, Mixes, Library and Search. Profile is a shell destination absent from the UIKit items, so its indicator retains the prior tab. No explicit back control appears on the Profile surface. | Keep the actual UIKit dock and no plus button. Ensure Profile has a clear path back to its originating screen, preserving selection and scroll/query state. Verify all four tabs, expand/collapse of mini-player, Search keyboard dismissal/restoration, and last-row clearance. Verify the transparent host forwards card/list gestures. |
| P2 | Masthead uses bell and unread dots, though it opens a list of all feed picks. The New releases sheet also lists unfiltered picks. | Use a truthful Browse mixes label and icon. Remove the unsupported unread indication. If genuine release data is introduced later, restore a dedicated release surface. |
| P2 | Picked for you is just feed items after the first two, and More to explore reverses the same list. Recently played appears after repeated rails. | Name generic suggestions accurately (Explore mixes), show distinct items where sufficient unique data exists, and skip empty sections gracefully. Prioritize Recently played when available. Real personalization can arrive in the discovery cycle. Retain artwork and peeking rail proportions. |
| P2 | Rails intentionally peek beyond the card boundaries. The historical contact sheet shows small gray secondary text. | Keep coherent 16–20 pt gutters, art/shadows within the viewport and legible secondary labels. Use stable spacing, artwork accessibility names and a large-text layout. Preserve requested cover proportions and scroll physics. |

## Whole-app route inventory for follow-up

| Surface | Interaction coverage to carry forward | Cycle |
| --- | --- | --- |
| Launch and discovery | Cache load, refresh, empty/error, cover opening/direct play, recent history, scroll, selected tab and mini-player fit | 01–02 |
| Search | Query focus, suggestion, submit/filter, empty/failure/retry, category, keyboard and tab restoration | 02 |
| Library/Manage | Album/playlist segment, sort/grid size, group detail, create/import, downloads, empty sections, persistence | 03 |
| Now Playing/Queue | Start/pause/skip, scrub, expand/collapse, queue editing, like/save, track completion, background/lock screen | 04 |
| Lyrics | Synced scroll, seek from line, no lyrics/loading, style and fallback | 05 |
| Alternate styles | Style selector, turntable, full view, iPod, bedside, cover, controls and motion priorities | 06 |
| Profile/Audio Lab | Entry/exit, edit settings, state persistence, real sound behavior where device testing is available | 07 |
| Offline and accessibility | Provider/URL failure, stale cache, downloaded/local media, retry, VoiceOver, Reduce Motion, Dynamic Type | 08 |
| Cross-screen UX | Selection and mini-player state, navigation history, gesture interruption, coherent type and hierarchy | 09 |
| Regression | All available end-to-end tests and physical iPhone checks if accessible, record remaining issues | 10 |

## Acceptance gate

Cycle 01 includes the broad Music X smoke test and focused Home/cover navigation actions. Record the actual candidate commit and run. Capture launch/Home, native tabs with mini-player, destination from a cover and Profile. Compare before and after interactions where possible. If a test fails, fix it or leave the affected test open. Fixture audio and browsing cannot establish live-account or physical-device parity.
