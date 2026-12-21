# Cycle 02 · Static review of 20159fb

**Runtime verdict pending.** Scope is RecordingSearch in Rebuild/RecordingBrowse.swift and testMusicXSearchRecoveryAndFilters in UITests/MochyUITests.swift. No result from cycle 1 candidate b216f62 or from cycle 2 is inferred.

## Changes with evidence

- [Baseline screenshot 09](file:///C:/Users/Khushal/Downloads/MusicX-QA/cycle-00-baseline/screenshots.jpg) from [50654003635](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/50654003635) had sampled contrast ceilings of 3.46 and 2.39 for two mood captions. See [measurement details](cycle-01-baseline-run.md). Lines 325–344 now specify white captions over dark gradients and optional artwork. Re-measure raw candidate captures of the same cards. The fixture category alone cannot establish palette-wide coverage.
- Request now includes a revision (28–35). beginRequest clears results and increments revision (232–237). submit invokes it (249–259), loadResults checks active identity and cancellation (285–294). The categories error path now offers retry (113–122). Replay same-term submission, explicit Retry and filter changes separately.

## Open risks and acceptance tests

1. **High · Local content unreachable.** matchingLibrary (219–229) eagerly scans IDs and truncates to twelve, including submitted results. librarySection (212–217) offers no expansion. Import fifteen tracks sharing an artist, search offline and open row fifteen. Preserve a short draft preview but expose all submitted matches and their playback context. Measure typing responsiveness on a large library.
2. **High · Race coverage.** The UI helper clears before each submission. Alpha sleeps 950 ms and Beta 100 ms (375–393). Test scheduling can allow Alpha to finish before Beta starts. The fixture sleep also exits on cancellation. Hold Alpha with a controlled barrier, confirm Beta commits, release Alpha, and verify the selected track ID. Separately replace a populated query without clearing it and assert no old actionable rows during loading.
3. **Important · Weak selectors.** The test uses global static text lookups for Home audio 1/2/3 and Fixture album. Repeated titles in a mini-player or hidden stack can distort results. Scope to catalog row identifiers, tap the matched row and assert playback identity. Verify the history list after clearing and relaunching.
4. **Important · Missing live coverage.** Debug searchCatalog bypasses Catalog.find (375–395). Test provider failure, empty results, category destination, offline-only matches, repeated filter switches, and keyboard dismissal using recorded inputs.

## Library handoff

Baseline captures 07 and 08 showed an identical picker and grid. Assert both selection and a unique playlist. Inspect VeloraGrid.data for unordered Set iteration and mixed feed ownership. RecordingLibrary.songs (408–412) omits download-only IDs unlike matchingLibrary (222). Cached filters downloads and Albums groups by title alone. Replay a downloaded unsaved song and two artists with the same album title.
