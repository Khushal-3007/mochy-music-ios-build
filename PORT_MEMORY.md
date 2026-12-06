# Mochy Music port memory

## References and delivery

- Android archive `Mochy-Music-main.zip`. The previous archive comparison found the same 2,882 file paths and file hashes as `Mochy-Music-mochy-8.5.2.zip`. The Gradle version is `8.5.1 build#1313`.
- Visual acceptance reference `WhatsApp Video 2026-12-07 at 3.01.36 AM.mp4`. Media duration is 646.636300 seconds at 576×1296. The timestamp audit is in `VIDEO_PARITY.md`.
- The previous preview was built from `ebba1d4d351162fbfb3d9c014f134440ae1ba68b`, run `47655534645`. Its simulator tested an offline Home fallback, direct-link metadata, and selected playback/settings actions. Those tests did not cover a populated first-run Home against this recording. [Previous build](https://github.com/Khushal-3007/mochy-music-ios-port/actions/runs/47655534645)
- GitHub CLI reports `Khushal-3007` and administrator access to `Khushal-3007/mochy-music-ios-port`. The user authorized choosing the repository. Use this existing private alternate repository.
- The newest prior device preview is commit `088199f4c2f69356dfbbe0b3b3c06d1c6bfc069d`, run `47686938993`, artifact `16003656748`. Downloaded to `Downloads/MochyMusic-preview-088199f/`. The live probe got Home, Explore, moods and radio, and advanced one track. Adele's Hello failed at stream resolution. The workflow reports the live probe as allowed to fail.

## Current batch

The whole recording has a chronological frame review and interval map in `VIDEO_PARITY.md`. Detailed gesture and animation comparison remains pending. The prior Home had no independent genre feed and filtered Explore shelves by two English title fragments, even when Home supplied no recommendations. This batch publishes Home, Explore, and fresh-profile genre results as each completes, retains each warm cache, and exposes usable Explore shelves when the usual Home feed is empty. Fresh genre discovery follows `HomeRecommender.genres` and `ListeningGenres`; listening-weighted artist genre matching remains open. GitHub simulator evidence for the Explore fallback and the live genre probe is pending. Next, compare the populated Home, port its recent/ranked rails and special carousel pages from the Android source, then trace each control while replaying the recording.

Private CI run `47713608753` failed before a runner started. GitHub's job annotation cited failed recent payments or the spending limit. A clean snapshot of the GPL iOS port will be built through a separate public repository under the same authorized alternate account. The submitted recording, personal screenshots, credentials and private repository history stay local or private.

The next Home batch implements Most Played and History from stored events, including column snapping, real track menus and detail navigation. Most Played uses a rolling 30-day window and a 20-track limit. The video review still needs matched profile data, recent album and playlist interleaving, the Liked tile gate and special carousel states.
