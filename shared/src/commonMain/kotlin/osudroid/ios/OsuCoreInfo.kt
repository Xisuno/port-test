package osudroid.ios

import com.osudroid.GameMode
import com.osudroid.beatmaps.parser.BeatmapParser

/**
 * Entry points of the shared osu!droid core that the iOS app calls from Swift.
 */
object OsuCoreInfo {
    fun describe(): String = "osu!droid core (Kotlin Multiplatform) loaded on iOS."

    /**
     * Parses the `.osu` file at [path] as osu!standard and describes it in a few lines, or describes why it failed.
     */
    fun summarizeBeatmap(path: String): String = try {
        val beatmap = BeatmapParser(path).parse(withHitObjects = true, mode = GameMode.Standard)
        val metadata = beatmap.metadata
        val objects = beatmap.hitObjects
        val difficulty = beatmap.difficulty

        buildString {
            appendLine("${metadata.artist} - ${metadata.title} [${metadata.version}]")
            appendLine("Mapped by ${metadata.creator}")
            appendLine("${objects.circleCount} circles, ${objects.sliderCount} sliders, ${objects.spinnerCount} spinners")
            append("OD ${difficulty.od}, HP ${difficulty.hp}, AR ${difficulty.ar}")
        }
    } catch (e: Exception) {
        "Could not read beatmap: ${e.message ?: e::class.simpleName}"
    }
}
