# Whole-app cycle 01 static review

Reviewed c24f14a and 71c0e76 source changes. Visual evidence is the historical Cycle 10 iPhone 17 Pro fixture contact sheet. New-candidate capture and runtime measurements are pending.

| Priority | Finding and correction |
|---|---|
| P0 | Player still loads local images synchronously and bypasses recovered covers for metadata-only tracks on Now Playing/lock screen (`Player.loadCurrent`). Use the same async, generation-safe artwork path across the app and Now Playing. |
| P0 | Reimport repairs library artwork, but a stale track snapshot from the queue can overwrite the repaired track at playback (`Player.clock`). Merge provider metadata without destroying good art, and use the latest track identity when reading artwork. |
| P1 | `ArtworkLoader` coalesces requests and decodes off the main actor. However, shared tasks survive vanished rows, an absent image never re-attempts while its view key is unchanged, and `VeloraCover` requests 960px renditions even for 26pt miniature art. Use appropriately sized requests, limit concurrent missing-cover resolution and verify scrolling, retry and cache behavior. |
| P1 | 15 Hz playback ticks have been detached from `Player` and isolated to shared `PlaybackClock` observers in the compiled entry point. Full Flagship/Cover/Turntable/iPod/Lyrics view bodies still observe the clock; UI responsiveness remains to be measured. `Library.change` still writes the full library synchronously every checkpoint. |
| P1 | Library and Home surfaces with collections may show a generic dark note box when the cover cannot load. Pass a collection title through `RecordingArt`, maintain distinct generated fallback identity, and exercise live cover loading and failures. |
| P1 | Home loading cards contain empty gray rectangles without visible progress status. Replace with concise loading status, preserving cached real content when available. |
| P1 | Cycle 10 visually shows four distinct root headers: centered Home/Mixes logo, Library control row without title, and left-aligned Search title. Use the existing `RecordingHeader` as a common masthead with stable 16–20pt gutters, consistent title scale and 44pt action targets. Place Library filter/sort/view controls on the row below. Give text-only Manage and import actions an icon and clear button surface. |
| P1 | Profile and Audio Lab are black while all root tabs are white. Adopt the same system background, hierarchical type, tint and surface treatment in profile/management, with artwork-driven color retained for playback. Use accessible, labeled controls and a consistent back affordance. |
| P1 | Search mood cards repeat the same music glyph on every dark rectangle. Use available provider art; otherwise use meaningful mood/genre-specific SF Symbols and a coherent category-card system. Keep nominal 44pt action targets and consistent corner radii. |
| P1 | Mixes mini transport and floating dock crowd the lower content in historical capture. Preserve the deck and native dock, ensure 44pt transport targets and reliable bottom scroll clearance. Confirm the final row has usable ellipsis and no overlap persists at full scroll. |

Rerun changed-screen captures and actual interactions with imported playlist data and live provider images. Exercise Now Playing artwork, playback clock/seek/lyrics, history recency, 500+ track scrolling, network recovery, and all root tabs in the same test session. The fixture colors prove artwork states render but cannot establish live-provider success or frame timing.
