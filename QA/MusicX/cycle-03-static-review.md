# Cycle 03 · Source-only preflight

**Candidate cec9afd, runtime pending.** Cycle 1 07 and 08 raw screenshots had identical grid pixels with changed segmented selection. Cycle 2 07 and 08 likewise remained synthetic grids. This pass inspects cec9afd source and test, without claiming a cycle 3 execution.

## Improved implementation to replay

- Rebuild/RecordingBrowse.swift 413–444 introduces orderedMusicXTracks (first occurrence order across saved, liked, playlist and valid downloads) and groups albums by length-prefixed artist and album title. Unlabelled singles retain track identity. Replay disambiguation with two albums named identically by different artists, multiple tracks per album and a relaunch.
- VeloraGrid local/discover and visible functions in Rebuild/Velora.swift 693–719 now separate ownership, filter aggregate artist/title/album metadata and retain internal track order when reversing collection order. The custom segment (801–810) has explicit selected accessibility trait.
- RecordingBrowse.swift 655–727 now allows adding available tracks without duplication, renaming, removal, and destructive confirmation. Library.download in Mochy/Library.swift 151–185 tracks pending IDs, detects a missing downloaded file, validates audio, and throws on failed persistence. removeDownload 189–202 restricts file removal to generated unreferenced names.

## Still required

1. **Local playlist editing discoverability.** VeloraGrid.collectionGrid 813–833 uses Button/open(mix) for every tile, including a newly created empty owned playlist. Edit playlist is available only by context menu. Tap an empty owned playlist title and find the normal Add Songs path. If it instead opens an empty deck, direct owned-playlist navigation should land in reactive RecordingPlaylistDetail (while Play remains in detail). That destination is already present via Manage. Make editing comfortably discoverable for users unfamiliar with long-press.
2. **Lifecycle coverage incomplete.** testMusicXLibraryLifecycle in UITests/MochyUITests.swift creates unique name, adds one fixture track and renames. No relaunch, removal, album collision, download-only track, or stale-download assertion. The existing count "1 songs" encodes a grammar defect. Verify singular/plural and persistence. Add unique fixture track IDs and check ordering, use selected segment trait.
3. **Collection discovery empty/error.** VeloraGrid.task catches all catalog fetch errors with try? and records an empty array, with no explicit failure or retry. Launch with fixture no owned albums, simulate catalog unavailability and ensure a clear recovery path. Distinguish no collection from no network in Browse. Search query with no match also needs a clear search action.
4. **Playlist order controls.** RecordingPlaylistDetail uses swipe and menu removal but no reorder controls. Inspect expected feature from previous app and make row occurrence identity stable if legacy playlists contain duplicate IDs. Verify drag-to-reorder, play resulting order, preserve current queue behavior. A playlist's Add Songs sheet currently offers only available saved songs; if no saved songs, explain how to find them.
5. **On-disk integrity limitation.** fileURL proves a regular file exists. Cycle03 downloaded and offline filters validate file existence only. Download writes validate audio once. To cover truncated/corrupt existing file and stale references, seed dedicated controlled test fixtures and verify playback or clear error with safe recovery. Never run deletion tests on user files. A local import copied into a UUID file must preserve original external document.

Reference patterns: [Apple playlist creation and editing](https://support.apple.com/en-euro/guide/iphone/iph21addc265/ios) and [Spotify scoped library sorting](https://support.spotify.com/ca-en/article/sort-and-filter/).

**Changes required pending runtime and complete lifecycle checks.**
