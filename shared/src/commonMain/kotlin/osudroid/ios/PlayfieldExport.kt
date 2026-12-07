package osudroid.ios

import com.osudroid.GameMode
import com.osudroid.beatmaps.StandardHitWindow
import com.osudroid.beatmaps.hitobjects.Slider
import com.osudroid.beatmaps.hitobjects.Spinner
import com.osudroid.beatmaps.parser.BeatmapParser
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

/**
 * One hit object ready to be drawn by the iOS playfield. All positions are in osu!pixels (512x384 field) with stacking
 * already applied. [type] is 0 for a circle, 1 for a slider and 2 for a spinner.
 */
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
    val path: List<Float>
)

@Serializable
class PlayfieldData(
    val title: String,
    val artist: String,
    val version: String,
    val creator: String,
    val audioFilename: String,
    val od: Float,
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

    fun build(path: String): PlayfieldData {
        val beatmap = BeatmapParser(path).parse(withHitObjects = true, mode = GameMode.Standard)
        val playable = beatmap.createStandardPlayableBeatmap()
        val od = playable.difficulty.od
        val window = StandardHitWindow(od)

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
                path = path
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
