# osudroid-ios

Port of osu!droid (Apache-2.0, see LICENSE-osu-droid.md) to iOS 16.6+.

Status: step 0. The IPA job builds a minimal SwiftUI shell linked against a Kotlin Multiplatform framework.
`core-import/` holds osu!droid's portable code (beatmaps, difficulty, mods, math, utils) copied unmodified except
for three Android-only files that were left out; the `core-compile` job shows what still blocks it on iOS.

The IPA is unsigned: sign it when sideloading (Sideloadly, AltStore, TrollStore, or your own certificate).
