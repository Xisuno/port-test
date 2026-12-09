# osu!droid iOS port: handoff

## What exists
- `core-import/`: osu!droid's portable Kotlin (beatmaps, difficulty, mods, math, utils) compiled for iOS with Kotlin/Native.
  Android-only pieces were replaced by `shared/src/commonMain/kotlin/com/osudroid/compat/` (format, Log, File, PointF).
- `shared/.../osudroid/ios/`: export of a beatmap as JSON for the Swift game engine (`PlayfieldExport.kt`).
- `iosApp/Sources/`: SwiftUI library, Canvas game engine (`GameEngine.swift`), multi-touch view, music (`AudioTrack`),
  hit sounds (`SoundBank`, WAV converted from osu!droid's OGG in `iosApp/Resources`).
- CI (`.github/workflows/build-ipa.yml`) builds the unsigned IPA and runs the Kotlin tests on macOS; logs go to the
  `ci-logs` branch.

## Measured (user tested on device)
- Parsed counts/OD/HP/AR of a real beatmap match the osu! website; standard star rating 5.90 vs 5.89 on the site.
- Multi-touch works with osu!droid's press rule (a held finger on the object lets other fingers tap anywhere).
- AR 9.8 map: formula preempt is 479 ms, 61 fps. Approach speed matching osu!droid needed multiplier 1.15 (no mods)
  and 1.05 (Hard Rock) on the engine's own AR 9.8 timing.

## Assumptions / unknown
- Approach multiplier default 1.15 is empirical. Cause not found: the core and the original game use the standard
  AR-to-preempt formula and the original has no AR adjustment. Open question: is it a constant factor or AR dependent?
  Next check: same comparison on a low-AR map (about AR 5-8).
- Hard Rock is not implemented in the engine. In the core it should cap AR at 10; confirm in `ModHardRock`.
- Circles are drawn at 0.92 of osu!droid's size (user request); hit areas are exact.

## Not done
- StatisticV2/Replay port, Room/SQLite library, Metal renderer, mods in the engine, spinner judgement, custom skins and
  beatmap-provided samples, score screen, HP/fail.
