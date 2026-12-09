package osudroid.ios

import com.osudroid.GameMode
import com.osudroid.beatmaps.hitobjects.BankHitSampleInfo
import com.osudroid.beatmaps.hitobjects.HitSampleInfo
import com.osudroid.beatmaps.hitobjects.Slider
import com.osudroid.beatmaps.hitobjects.Spinner
import com.osudroid.beatmaps.hitobjects.sliderobject.SliderTick
import com.osudroid.beatmaps.parser.BeatmapParser
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/**
 * One hit object ready to be drawn by the iOS playfield. All positions are in osu!pixels (512x384 field) with stacking
 * already applied. [type] is 0 for a circle, 1 for a slider and 2 for a spinner.
 */
/**
 * A slider event after its head: a tick, a repeat or the tail. [kind] is 0 for a tick, 1 for a repeat and 2 for the
 * tail. [samples] are default skin sample names such as `normal-slidertick`.
 */
@Serializable
class SliderEvent(val time: Double, val kind: Int, val samples: List<String>)

@Serializable
class PlayfieldObject(
    val type: Int,
    val time: Double,
    val endTime: Double,
    val x: Float,
    val y: Float,
    val newCombo: Boolean,
    val comboIndex: Int,
    val indexInCombo: Int,
    val preempt: Double,
    val fadeIn: Double,
    val radius: Float,
    val spans: Int,
    /** Slider path as absolute x, y pairs in osu!pixels. Empty for circles and spinners. */
    val path: List<Float>,
    /** Default skin sample names played when the circle or slider head is hit, such as `normal-hitnormal`. */
    val headSamples: List<String> = emptyList(),
    /** Ticks, repeats and tail of a slider in time order. Empty for circles and spinners. */
    val events: List<SliderEvent> = emptyList()
)

@Serializable
class PlayfieldData(
    val title: String,
    val artist: String,
    val version: String,
    val creator: String,
    val audioFilename: String,
    val od: Float,
    val ar: Float,
    val cs: Float,
    val greatWindow: Double,
    val okWindow: Double,
    val mehWindow: Double,
    /** Combo colors as 0xRRGGBB. May be empty, the app then uses its own defaults. */
    val comboColors: List<Int>,
    val objects: List<PlayfieldObject>
)

@Serializable
class PlayfieldError(val error: String)

/**
 * Exports a beatmap, converted for osu!standard with no mods, as JSON for the Swift playfield.
 */
object PlayfieldExport {
    private val json = Json { encodeDefaults = true }

    /** Returns [PlayfieldData] as JSON, or a [PlayfieldError] as JSON when the beatmap cannot be read. */
    fun load(path: String): String = try {
        json.encodeToString(build(path))
    } catch (e: Exception) {
        json.encodeToString(PlayfieldError(e.message ?: e::class.simpleName ?: "unknown error"))
    }

    private fun sampleNames(samples: List<HitSampleInfo>) =
        samples.filterIsInstance<BankHitSampleInfo>().map { "${it.bank.prefix.ifEmpty { "normal" }}-${it.name}" }

    private fun sliderEvents(slider: Slider): List<SliderEvent> {
        val bank = slider.samples.filterIsInstance<BankHitSampleInfo>().firstOrNull()?.bank?.prefix
            ?.ifEmpty { "normal" } ?: "normal"
        val spanDuration = (slider.endTime - slider.startTime) / slider.spanCount
        val events = ArrayList<SliderEvent>()

        for (tick in slider.nestedHitObjects.filterIsInstance<SliderTick>()) {
            events.add(SliderEvent(tick.startTime, 0, listOf("$bank-slidertick")))
        }

        for (node in 1..slider.spanCount) {
            val last = node == slider.spanCount
            events.add(
                SliderEvent(
                    if (last) slider.endTime else slider.startTime + node * spanDuration,
                    if (last) 2 else 1,
                    sampleNames(slider.nodeSamples.getOrNull(node) ?: slider.samples)
                )
            )
        }

        return events.sortedBy { it.time }
    }

    fun build(path: String): PlayfieldData {
        // osu!droid converts beatmaps for its own game mode: larger objects (droidCSToDroidScale), its own stack
        // offset and its own hit windows. Using the Standard conversion made hit circles smaller and harder to hit.
        val beatmap = BeatmapParser(path).parse(withHitObjects = true, mode = GameMode.Droid)
        val playable = beatmap.createDroidPlayableBeatmap()
        val od = playable.difficulty.od
        val window = playable.hitWindow

        val objects = playable.hitObjects.objects.map { obj ->
            val stacked = obj.gameplayStackedPosition
            val path = ArrayList<Float>()
            var spans = 1

            if (obj is Slider) {
                spans = obj.spanCount
                for (point in obj.path.calculatedPath) {
                    path.add(stacked.x + point.x)
                    path.add(stacked.y + point.y)
                }
            }

            PlayfieldObject(
                type = when (obj) {
                    is Slider -> 1
                    is Spinner -> 2
                    else -> 0
                },
                time = obj.startTime,
                endTime = obj.endTime,
                x = stacked.x,
                y = stacked.y,
                newCombo = obj.isNewCombo,
                comboIndex = obj.comboIndexWithOffsets,
                indexInCombo = obj.indexInCurrentCombo,
                preempt = obj.timePreempt,
                fadeIn = obj.timeFadeIn,
                radius = obj.gameplayRadius.toFloat(),
                spans = spans,
                path = path,
                headSamples = sampleNames(if (obj is Slider) obj.nodeSamples.getOrNull(0) ?: obj.samples else obj.samples),
                events = if (obj is Slider) sliderEvents(obj) else emptyList()
            )
        }

        val metadata = playable.metadata
        return PlayfieldData(
            title = metadata.title,
            artist = metadata.artist,
            version = metadata.version,
            creator = metadata.creator,
            audioFilename = playable.general.audioFilename,
            od = od,
            ar = playable.difficulty.ar,
            cs = playable.difficulty.difficultyCS,
            greatWindow = window.greatWindow,
            okWindow = window.okWindow,
            mehWindow = window.mehWindow,
            comboColors = playable.colors.comboColors.map {
                (it.color.redInt shl 16) or (it.color.greenInt shl 8) or it.color.blueInt
            },
            objects = objects
        )
    }
}
