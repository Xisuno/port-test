package osudroid.ios

import com.osudroid.beatmaps.DroidHitWindow
import com.osudroid.utils.CircleSizeCalculator
import kotlinx.serialization.json.Json
import okio.FileSystem
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class PlayfieldExportTest {
    private val lines = listOf(
        "osu file format v14", "", "[General]", "AudioFilename: audio.mp3", "Mode: 0", "",
        "[Metadata]", "Title:Test Song", "Artist:Test Artist", "Creator:Tester", "Version:Easy",
        "BeatmapID:0", "BeatmapSetID:-1", "",
        "[Difficulty]", "HPDrainRate:5", "CircleSize:4", "OverallDifficulty:6", "ApproachRate:7",
        "SliderMultiplier:1.4", "SliderTickRate:1", "",
        "[TimingPoints]", "0,500,4,2,1,60,1,0", "",
        "[HitObjects]",
        "256,192,1000,1,0,0:0:0:0:",
        "300,200,1500,5,0,0:0:0:0:",
        "100,100,2000,2,0,L|200:100,1,100",
        "400,300,3000,1,0,0:0:0:0:",
        "256,192,4000,12,0,5000,0:0:0:0:"
    )

    private fun writeSample(): String {
        val path = FileSystem.SYSTEM_TEMPORARY_DIRECTORY / "osudroid-ios-playfield-test.osu"
        FileSystem.SYSTEM.write(path) { writeUtf8(lines.joinToString("\n", postfix = "\n")) }
        return path.toString()
    }

    @Test
    fun exportsObjectsAsJson() {
        val data = Json.decodeFromString<PlayfieldData>(PlayfieldExport.load(writeSample()))

        assertEquals("Test Song", data.title)
        assertEquals(listOf(0, 0, 1, 0, 2), data.objects.map { it.type })
        assertEquals(listOf(1000.0, 1500.0, 2000.0, 3000.0, 4000.0), data.objects.map { it.time })
        assertEquals(5000.0, data.objects[4].endTime)
        assertTrue(data.objects.all { it.preempt > 0 && it.radius > 0f })
        assertTrue(data.greatWindow < data.okWindow && data.okWindow < data.mehWindow)
    }

    @Test
    fun sliderPathIsAbsoluteAndEndsAtSliderEnd() {
        val slider = Json.decodeFromString<PlayfieldData>(PlayfieldExport.load(writeSample())).objects[2]

        assertTrue(slider.path.size >= 4)
        assertEquals(100f, slider.path[0])
        assertEquals(100f, slider.path[1])
        assertEquals(1, slider.spans)
        assertTrue(slider.endTime > slider.time)
    }

    @Test
    fun reportsErrorsAsJson() {
        val result = PlayfieldExport.load("/nonexistent/file.osu")
        assertTrue(result.startsWith("{\"error\""), result)
    }

    @Test
    fun exportsSamplesAndSliderEvents() {
        val data = Json.decodeFromString<PlayfieldData>(PlayfieldExport.load(writeSample()))

        // Every circle plays a hitnormal sample from some bank; a sample name is "<bank>-<name>".
        assertTrue(data.objects[0].headSamples.any { it.endsWith("-hitnormal") }, data.objects[0].headSamples.toString())
        assertTrue(data.objects[2].headSamples.any { it.endsWith("-hitnormal") }, data.objects[2].headSamples.toString())

        // The sample slider is 100 px long, shorter than one tick distance, so it has only its tail as an event.
        val slider = data.objects[2]
        assertEquals(1, slider.events.size)
        assertEquals(2, slider.events[0].kind)
        assertEquals(slider.endTime, slider.events[0].time)
        assertTrue(data.objects[0].events.isEmpty())
    }

    @Test
    fun usesDroidHitWindows() {
        val data = Json.decodeFromString<PlayfieldData>(PlayfieldExport.load(writeSample()))

        // The sample map has OD 6: droid windows are 75 + 5 * (5 - OD), 150 + 10 * (5 - OD) and 250 + 10 * (5 - OD).
        assertEquals(70.0, data.greatWindow)
        assertEquals(140.0, data.okWindow)
        assertEquals(240.0, data.mehWindow)
    }

    @Test
    fun usesDroidHitWindowsAndDroidObjectSize() {
        val data = Json.decodeFromString<PlayfieldData>(PlayfieldExport.load(writeSample()))
        val window = DroidHitWindow(6f)

        assertEquals(window.greatWindow, data.greatWindow)
        assertEquals(window.okWindow, data.okWindow)
        assertEquals(window.mehWindow, data.mehWindow)
        assertEquals(64f * CircleSizeCalculator.droidCSToDroidScale(4f), data.objects[0].radius, 0.01f)
    }
}
