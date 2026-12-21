# Cycle 02 · Independent post-build review

**Changes required; the regression suite is red.** Candidate 20159fb, [run 50655573747](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50655573747). Device compile and IPA verification passed. XCTest reported one passed, one failed. The [17 captures](file:///C:/Users/Khushal/Downloads/MusicX-QA/cycle-02/screenshots.jpg) and raw manifest are available. This is a DEBUG fixture for failure, retry and catalog results; the broad smoke uses actual search suggestions and moods, rather than proving all live provider behavior.

## Actual results and diagnosis

- Search categories failure C12BCBDC-A93F-4B77-B955-17B0C93F321C.png shows an actionable Retry categories control. XCTest continued after retry and found Fixture category. No category-detail destination was captured.
- Beta result 5873B58A-1677-41A4-BADD-98FB8153CCFC.png shows query beta, All selected, and exactly one visible catalog row, Home audio 2. The assertion immediately preceding this screenshot is global XCTAssertFalse(app.staticTexts["Home audio 1"].exists), which failed. The screenshot contradicts the claim that Home audio 1 remained visible. Underlying or otherwise nonvisible AX elements are a plausible explanation; exact hidden element origin was not captured. Scope tests to the visible catalog result container/row IDs; assert selected result's stable track identity after tap. Keep the suite failure open until a scoped replay passes. Alpha delay 950 ms and Clear before Beta cannot establish actual overlap; use a deterministic test barrier for a deliberately late Alpha response and assert Beta remains the active catalog afterward.
- Album filter 6AAE32DB-BA63-47CA-8964-141736AA72F6.png shows Albums selected and Fixture album. No collection page or album playback interaction was captured.
- Search failure 18E3BBA4-DB29-4EB3-B8E7-C696A6F56701.png captures retry error. C7E6AB12-6A9D-4A3B-9BAC-5D603730A99E.png visibly displays Home audio 3 after tapping Retry search. These narrow failure and recovery transitions were actually exercised.
- 09 Search FDB68D56-79C9-48CA-BF25-40321D6CEFC9.png demonstrates improved white category labels and explicit music icon instead of old black sleeves. Background sample at pixel (108,1357) is RGB (69,78,93), white-to-background contrast 8.40:1. Christmas background at (656,1357) RGB (27,70,32), 10.81:1 with white. These are representative spot measurements and do not prove all palettes.
- 10 Search editing F0A696C3-069A-49A2-A342-7B49C466B9C6.png shows typed text and query-specific Search for Music X action, with suggestions. 09 also shows ordered history of retry/beta/alpha. This supports the visible state design. Removal, fill action, relaunch persistence, localized error and VoiceOver are still untested.

## Outstanding search UX

1. **Local match reachability.** See cycle-02-static-review.md. Submitted local matches truncate at twelve. Ensure the thirteenth and later matches remain actionable, using lazy rows and deterministic ordering; short draft preview can stay short.
2. **Filter discoverability.** At default dimensions the last Playlists chip is partly clipped on right in Beta capture and title is truncated. Natural peeking is useful, but scrolling, accessibility focus for all filters, and selected-state retention need a real test. Add horizontal leading/trailing breathing room and ensure full label visible when selected.
3. **Recovery CTA contrast and long-language sizing.** Retry chips are pale purple; error message/body and placeholder are light gray. Check contrast and largest Dynamic Type across the two captured errors. Preserve explicit retry and offline local matches.
4. **Result metadata and identity.** Fixture lacks artwork/artist in track rows, so no high-confidence statement about live art or artist disambiguation. Add a fixture with duplicate song titles and different artists/IDs, verify tapping correct row drives correct playback. Keep history and draft distinct.

## Cycle 03 handoff

Capture 07/08 (23AD500D-B318-47FD-A373-740623E4EF17.png / 45551AB5-9D89-4B35-A142-E937973A7975.png) still shows same six cards despite changed screen label; require actual selected collection semantics. Test local playlist creation with a unique title, add/remove/rename, stable saved order and persistence across relaunch. Test two artists sharing album name. Library download UI must represent only playable on-disk files; remove misleading cache alias. Exercise stale download entries and file import separately, avoid deleting user media.

Interaction references are [Apple's Create, edit, and delete music playlists](https://support.apple.com/en-euro/guide/iphone/iph21addc265/ios) for explicit create/add/edit flows and [Spotify Sort and filter](https://support.spotify.com/ca-en/article/sort-and-filter/) for scoped collection search and filters. The Music X design can stay original while retaining transparent collection provenance and accessible action paths.

**Review verdict remains changes required.** Fix scoped regression assertions, add deterministic overlap replay, and test actual playlist identity and local accessibility in following cycles. Do not claim a passed Cycle 02 simulator suite.
