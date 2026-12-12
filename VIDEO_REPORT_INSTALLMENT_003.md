# Mochy recording audit
## Installment 3 · Faster launch and first Home scroll, approximately 00:14–00:22

The user approved the staged Home reveal and requested less waiting, followed by the next timeline segment. The approved Devify art remains in the launch. The intentional in-app hold is now 700 ms followed by the existing fade. The Home chrome phase waits 75 ms and the placeholders phase waits 145 ms. Before the change, these waits were 4,100 ms, 1,240 ms and 520 ms. These values are configured delays rather than total launch measurements. Network, system launch and image decoding still contribute to total time.

Home can display recently cached catalog entries during background refresh. Each feed keeps a bounded snapshot of up to eight shelves with up to 16 entries in each shelf. The cache expires after four hours and skips tracks that carry a direct media URL. A first launch with an empty cache still needs a live response for remote recommendations. Local playback and listening history remain available from the library.

| Approximate recording range | Observed behavior | Port change and evidence |
| --- | --- | --- |
| 00:14–00:15 | The hero leaves the top edge, the lower section rises underneath it and the profile icon stays visible. | Track the hero's vertical travel. Bring a dark, blurred shade into the header as the hero passes behind it. |
| 00:15–00:16 | The leading mark gives way to the pinned Home title as the Recently Played rail moves toward the top. | Dissolve and blur between the mark and the title around the midpoint of the hero travel. The avatar and selected Home tab remain available. |
| 00:16–00:22 | Liked and the recent artwork rail give way to ranking rows and further personalized sections. The tab capsule and resumed mini-player stay near the bottom. | Preserve the existing independent rail gestures and ranking order. The test fixture seeds local history and likes to exercise vertical pinning and return. The recording profile's recommendations and artwork are different data. |

Reference samples are in `outputs/mochy-compressed-analysis/android-home-scroll.png`. The test checks that a swipe exposes the pinned title, the profile button and Home tab remain actionable, and swiping back dismisses the title. The following artist preview and personalized recommendation interactions remain a separate step. [CI build and simulator run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48912947117)

The first simulator capture showed the pinned header and fixed navigation, but the test failed an accessibility assertion during the scroll. The revised header inserts the accessible Home title when pinned and removes it when unpinned. The retest addresses that state transition. [Revised candidate](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48915324918)

The final rerun passed both simulator tests. It checked the faster launch reaches Home and the header pins and unpins on vertical swipes while the profile button and Home tab remain actionable. The screenshot evidence shows the Liked tile and Most Played rail with fixture data. Cache latency and total startup time on the physical iPhone remain unmeasured. [Successful run](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48918359040) · [Simulator recording](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48918359040/artifacts/16592283678) · [IPA and source](https://github.com/Khushal-3007/mochy-music-ios-build/actions/runs/48918359040/artifacts/16591508320)
