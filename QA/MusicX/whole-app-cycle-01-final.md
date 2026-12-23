# Whole-app cycle 01 final review

**Evidence:** [19 simulator captures](C:/Users/Khushal/Downloads/MusicX-QA/whole-app-01/screenshots.jpg), [raw attachment manifest](C:/Users/Khushal/Downloads/MusicX-QA/whole-app-01/raw/manifest.json), run 51140472408, iPhone 17 Pro. CI reported all three targeted tests passed: `testMusicXPlaybackNavigation`, `testMusicXWholeAppSmoke`, and `testVeloraLiveCatalog`. I inspected the contact sheet and the three full-resolution live-provider captures.

## Observed results

- Playback navigation captures show the same fixture track, cover and playing button state in Search, Library and Home. The Now Playing fixture displays 0:03 and Lyrics displays 0:04. Queue shows current/next tracks with their separate cover identities. Audio Lab visually reflects the 1× to 1.5× change.
- Live Home displays actual Christmas Hits and other themed playlist covers. Live Mixes shows identifiable Mariah Carey artwork with the selected title and artist, alongside distinct neighboring covers from its 89-track mix. Live Library displays three distinct, actual discovery album artworks beside generated local fixture covers.
- This establishes visible remote catalog imagery on those three surfaces and fixture-art continuity across tested tabs. The live catalog screenshots retain a local fixture track in the mini player, so real-track playback and lock screen artwork remain unverified. Spotify account artwork and cold/offline cache recovery also remain unverified.

## Visual findings and next acceptance

| Priority | Evidence and correction |
|---|---|
| P1 | Live Home card crops the top of the Christmas Hits embedded lettering. Preserve the intact cover ratio in the featured layout, with overlay copy remaining readable and separate from original cover text. |
| P1 | Home recent row shows the same green fixture cover twice. Deduplicate by track ID while honoring newest-first history. |
| P1 | Raw live Mixes and Library captures show the floating mini/tab bars covering titles and card metadata. Search similarly shows category cards beneath glass. Preserve the native navigation appearance, ensure bottom content can scroll clear, and reduce visible text collision in the default composition. |
| P1 | Live Library discovery covers have unequal top alignment within a row. Give tiles top alignment and reserve consistent title/detail height. Library lacks a root title while Home/Mixes use a center logo and Search uses a left title. Adopt a common masthead, then place Library sort/filter controls beneath it. |
| P1 | Search uses the same list-note glyph in every mood tile. Use actual images when present, meaningful category-specific symbols when absent, consistent button surfaces and readable contrast. Replace ambiguous text-only Manage with a labeled icon action. |
| P1 | Profile and Audio Lab introduce pitch-black backgrounds, different typography and tiny text while root tabs are light. Use shared system colors and typography, consistent back actions and 44pt controls. Playback surfaces may retain dynamic cover colors. |
| P1 | No elapsed-time or frame-rate metrics establish responsiveness beyond the passing navigation interaction. Follow with a large imported playlist, rapid tab/track switching, actual provider-track art in Now Playing, and measured seek/lyrics tests. |

The current capture set does not verify every control, every player style, or physical-device playback. Static artwork/persistence findings are tracked in `whole-app-cycle-01-static.md`; visual findings above have been shared with the developers for the next candidate.
