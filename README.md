# Mochy for iPhone

An unofficial, free native iOS port of [Mochy Music by realidkroo](https://github.com/realidkroo/mochy-music). The iOS preview uses SwiftUI and AVFoundation and targets iPhone with iOS 17 or later.

## Build and install

The **Build Mochy Music for AltStore Classic** workflow compiles the arm64 iPhone device target and runs the simulator and model checks. Its preview artifact contains the unsigned `MochyMusic.ipa`, its SHA-256, and the corresponding iOS source from the same commit. Open the IPA in [AltStore Classic on Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) to sign and install it with your Apple Account. For a local build on a Mac with Xcode and XcodeGen, run `bash Scripts/build-ipa.sh`.

## Status

This is a preview. The pinned source is `Mochy-Music-mochy-8.5.2.zip`. The Android Gradle version is `8.5.1 build#1313` with version code `74`. See the [file inventory](SOURCE_INVENTORY.tsv), [parity checklist](PARITY_CHECKLIST.tsv), and [reference evidence](REFERENCE.md). The [earlier Android port audit](ANDROID-PORT-AUDIT.md) records work inherited from the first iOS repository.

## Credits

The original Mochy Music project by realidkroo is the source of the feature design, application artwork and provider behavior. Mochy derives from ViviMusic and Metrolist. All project credits and attribution from the supplied Android snapshot are in [UPSTREAM.md](UPSTREAM.md). This project is distributed under [GPL-3.0](LICENSE). This iOS work was developed with Codex.
