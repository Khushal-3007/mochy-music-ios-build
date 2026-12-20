# Cycle 02 · Search and discovery preflight

Source baseline 7b6cfcf. Each case is pending simulator replay. Findings describe implementation only. Numbers below refer to RecordingSearch in Rebuild/RecordingBrowse.swift unless qualified.

| Priority | Reproduce | Expected | Source risk |
| --- | --- | --- | --- |
| High | Disconnect, submit a term under All, restore connection, resubmit unchanged | One fresh request and recoverable error | Lines 129–142 and 151–156 key requests by submitted text and filter only. Identical retries cannot change this key. |
| High | Populate A, delay B, submit B and tap first result | Only B can start playback as a B result | Lines 106–108 and 131–136 render the old results even during loading. |
| High | Open Search offline with empty history, reconnect | Explain discovery failure and offer retry without relaunch | Line 116 converts failure to an empty array. No failure state for moods. |
| Medium | Type A then B quickly, switch filters, clear while pending | No stale suggestions or late results. Return to browse state | Lines 117–142 check cancellation after requests. Verify clear and late completions. |
| Medium | Force primary error on Songs, then Albums | Correct provider-specific results or explicit recoverable failure | Mochy/Catalog.swift Catalog.find lines 144–155 falls back to Saavn only for All or Songs. Log request order. |
| Medium | Submit mixed-case duplicates, remove a term, relaunch and fill from history | One normalized history item per term. Removal persists. Fill leaves keyboard ready | Lines 48–73, 151–161 display six entries and retain up to twenty. |
| Medium | Inject suggestion response containing only media recommendations | Determine whether playable suggestions are discoverable | Mochy/Catalog.swift parseSuggestions returns media and queries. Lines 123–126 consume queries alone. Product decision pending. |

Capture the loading interval and final content together. Record the actual playing ID, query, filter, response order, keyboard coverage and tab restoration. Fixture replay can establish deterministic state transitions only. Live provider success requires a separate online run.
