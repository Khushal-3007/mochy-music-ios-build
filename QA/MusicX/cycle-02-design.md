# Music X — Cycle 02 design review

Scope: Search and discovery, including search results and linked media destinations. Source reviewed after commit 39ad7e3. The findings supplement cycle-02-preflight.md. They come from inspection and reference research. Current runtime acceptance remains pending.

## Product direction

Search should feel immediate and predictable. An empty query surfaces recent searches and browsable categories. Typing surfaces relevant suggestions, while submitting opens a stable result list with a clear scope. A saved song should be easy to find even if the catalog is unavailable. Results must safely distinguish songs, albums, artists, and playlists through their existing data and actions.

Apple Music offers browse categories, recent searches and Library/Apple Music scope. Spotify documents keyword and metadata search, including lyrics and genre filters. Music X can adopt clear search scopes, accurate filters and direct playback without copying a proprietary layout or promising unsupported provider features. [Apple Music search](https://support.apple.com/en-ie/guide/iphone/iph4b506b24d/ios), [Spotify search](https://support.spotify.com/us/article/search/).

## Findings and actionable design

| Priority | Source observation and user impact | Change and acceptance criterion |
| --- | --- | --- |
| P1 | RecordingSearch in RecordingBrowse.swift uses submitted text and filter as task identity. Repeated identical submission after an error does not refresh that task. Old results are still rendered while the new search is busy. Clearing cancels the old task but can leave busy state true. | Separate draft, submitted text, selected filter and request generation. Clear immediately resets all dependent state. Submit, filter change and retry start a fresh request and display a loading state or disable obsolete rows. Only matching generation may publish results. On network failure show a readable message and Retry. After success, tapping a row must start the matching ID, not a stale result. |
| P1 | Suggestions render when focus is active but can remain alongside history, moods or submitted results. SearchSuggestions includes media recommendations, yet RecordingSearch consumes only query strings. History fill and remove controls are 28 pt. | Empty field shows history/category browsing; changed nonempty draft shows suggestions or matching local content. Submit closes keyboard and retains the submitted term. Selecting a suggestion follows its existing semantics. Query suggestion submits; playable suggestion uses existing RecordingEntryAction. History fill preserves keyboard, remove persists, and tap submits. Provide clearly named 44 pt actions and a useful empty/no-suggestions message. |
| P1 | Mood loading silently converts errors to an empty collection, leaving a potentially empty browse screen. Collection detail uses a single task, plain error text, no recovery button, and no indication that entries and sections may both exist. | Represent browse loading, success, empty and error separately. Retry on current screen after recoverable failure. Category/collection entry preserves route and back state, gives clear title and content type, and renders genuinely available entries/sections. Explicit error and Retry when provider cannot return a collection. |
| P2 | Search is remote-only in its current route even though Library has saved tracks. The search placeholder advertises lyrics despite forwarding text to provider search, with no separate lyric lookup established. | Make local saved/downloaded matches discoverable under a visible Library scope or group. Match title, artist and album metadata, preserve track identity and avoid duplicates. Keep provider search distinct, communicate unavailable scope if offline. Use accurate placeholder language for tested capabilities. |
| P2 | Filters have a short visual capsule height of 33 pt. Selection is communicated through opacity only. Mood tiles have a fixed dark background and inherit primary text color in the light theme, creating a likely contrast problem. | Preserve compact chip styling with 44 pt hit areas, selected accessibility trait, adequate text contrast and a consistent horizontal arrangement. On mood art, use an explicit foreground ensuring legibility. Keep title and artist metadata clearly readable in result rows, name controls, and support larger text. |
| P2 | RecordingEntryRow distinguishes tracks from collections through action path but the type of each result can be visually ambiguous if titles overlap. | Include real artist/album/playlist context in metadata when available. Track taps play selected identity, collection taps browse corresponding collection, options remain a separate action. Preserve search state after returning from a collection, Home or Library. |

## Interaction acceptance matrix

| Sequence | Expected and evidence |
| --- | --- |
| Empty Search → browse → category → back | Meaningful loading or browse state, named tiles, correct collection and back navigation; capture empty and destination. |
| Type A, replace with B rapidly, submit B, A resolves late | Suggestions and results correspond to B only; verify row labels and actual playing ID in deterministic fixture. |
| Populate A → submit B → tap during loading | Obsolete A row cannot initiate playback as B. After B success, row activates B's real track ID. |
| Submit while offline → recover → Retry unchanged | New request identity, clear error, new results without relaunch, submitting unchanged term can rerun. |
| Type → clear during request → background/return | Query, results, loading/error and suggestions reset; no late task resurrects stale results. |
| Change filters rapidly | Only selected filter's new results visible, accessible selected state, loading and no results handled. |
| Search history submit, fill, remove and relaunch | Mixed-case duplicates normalized, removal persisted; fill focuses input without premature submission; input state remains coherent on tab return. |
| Find saved track while remote unavailable | Local track has explicit Library context and plays the correct media. No false claim that remote catalog is available. |
| Activate a playable suggestion and album/category | Track starts corresponding ID, collection navigates correctly; no stale keyboard or dock overlay. |

## Verification split

Run the broad smoke test plus focused search state and interaction assertions for the candidate. Use delayed fixture responses for deterministic cancellation and retry, a real online catalog probe for current provider behavior, and simulator captures of browse/typing/results/error states. A fixture demonstrates the code paths it exercises. End-to-end networking, live recommendations and hardware playback remain dependent on actual verification. Keep current approved player design, native UIKit tab bar and previous successful Home behaviors.
