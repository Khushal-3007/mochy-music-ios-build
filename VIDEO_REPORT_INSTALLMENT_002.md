# Mochy recording audit
## Installment 2 · Initial Home reveal, 00:06.64–00:12

The user approved the Devify splash and authorized only the first Home reveal. The Android reference was sampled at four images per second across the start of Home, with the source frame timestamps retained in the frame index. The timestamp display at the top of the recording is recorder chrome.

| Approximate range | Android picture | iOS change under review |
| --- | --- | --- |
| 06.64–07.9 | The upper-left mark, avatar, and selected Home tab are visible; the main viewport remains dark. | Stage the shell as soon as the approved splash fades. Keep the hero and scroll content hidden. |
| 07.9–08.4 | A short rail with muted rounded tiles and metadata appears. The resumed track becomes visible above the tabs. | Show a neutral placeholder rail, followed by normal feed rendering. Uncover the mini-player at this stage if playback state supplies a track. |
| 08.4–09.5 | A muted color wash and annual-card controls appear, then the large translucent year and artwork placeholders. | Fade in the existing Home content. The candidate test uses a deterministic generic hero; the annual-card-specific layers and footage data have separate coverage. |
| 09.5–12 | Card images and rail thumbnails continue resolving; the navigation stays in place. | The artwork loader and resulting feed handle available assets. Fixture artwork and account state differ from the recording. |

The Android capture sample sheet is `outputs/mochy-compressed-analysis/android-home-reveal-detail.png`. The staging delays start at the end of the approved app splash. Under Reduce Motion, Home goes directly to the available content. Switching tabs ends the initial reveal, so returning to Home does not replay it. The candidate changes only launch ordering and placeholders. The lyrics, mini-player controls, and Home feed selection logic are outside this stage. The 10-million-word report remains underway.

[Candidate build](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48907293917)

The final candidate starts Home's existing carousel timer only once the content is visible. Otherwise a carousel tick can occur while the splash and reveal still cover the first card. The previous candidate run was canceled before delivery. [Final candidate run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48907920043)

GitHub run 48907920043 passed the focused simulator test. The recorded frames show dark Home with header and selected tab, followed by the placeholder rail and the Release picks fixture hero. The fixture has no resumed track or populated annual card, so those states need a matched run. The unsigned arm64 IPA built from 86eb2ff24d47c229db665e7494d57b8030f3c6cf is in Downloads with verified SHA-256 3b599cdbb188ced574968a0256be38e3a35b38e4b0c19d4e00a885c6065e73b0. All 85 bundled source files matched the build commit. Physical installation and timing are unverified. [Captured iOS recording](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48907920043/artifacts/16588951015) · [IPA and source](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48907920043/artifacts/16588445823)
