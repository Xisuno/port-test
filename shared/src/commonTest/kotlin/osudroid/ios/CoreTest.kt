package osudroid.ios

import com.osudroid.GameMode
import com.osudroid.beatmaps.parser.BeatmapParser
import com.osudroid.compat.format
import com.osudroid.math.preciseRoundBy
import okio.FileSystem
import okio.Path.Companion.toPath
import ru.nsu.ccfit.zuev.osu.helper.FileUtils
import com.osudroid.compat.io.File
import kotlin.test.Test
import kotlin.test.assertEquals

class CoreTest {
    private val beatmapLines = listOf(
        "osu file format v14",
        "",
        "[General]",
        "AudioFilename: audio.mp3",
        "Mode: 0",
        "",
        "[Metadata]",
        "Title:Test Song",
        "Artist:Test Artist",
        "Creator:Tester",
        "Version:Easy",
        "BeatmapID:0",
        "BeatmapSetID:-1",
        "",
        "[Difficulty]",
        "HPDrainRate:5",
        "CircleSize:4",
        "OverallDifficulty:6",
        "ApproachRate:7",
        "SliderMultiplier:1.4",
        "SliderTickRate:1",
        "",
        "[TimingPoints]",
        "0,500,4,2,1,60,1,0",
        "",
        "[HitObjects]",
        "256,192,1000,1,0,0:0:0:0:",
        "300,200,1500,5,0,0:0:0:0:",
        "100,100,2000,2,0,L|200:100,1,100",
        "400,300,3000,1,0,0:0:0:0:",
        "256,192,4000,12,0,5000,0:0:0:0:"
    )

    private fun writeSample(): String {
        val path = FileSystem.SYSTEM_TEMPORARY_DIRECTORY / "osudroid-ios-core-test.osu"
        FileSystem.SYSTEM.write(path) { writeUtf8(beatmapLines.joinToString("\n", postfix = "\n")) }
        return path.toString()
    }

    @Test
    fun md5MatchesPythonHashlib() {
        assertEquals("f84089e255b69e4d3edead28e597eb08", FileUtils.getMD5Checksum(File(writeSample())))
    }

    @Test
    fun parsesMetadataAndHitObjects() {
        val beatmap = BeatmapParser(writeSample()).parse(withHitObjects = true, mode = GameMode.Standard)

        assertEquals("Test Song", beatmap.metadata.title)
        assertEquals("Test Artist", beatmap.metadata.artist)
        assertEquals("Easy", beatmap.metadata.version)
        assertEquals(6f, beatmap.difficulty.od)
        assertEquals(5f, beatmap.difficulty.hp)
        assertEquals(3, beatmap.hitObjects.circleCount)
        assertEquals(1, beatmap.hitObjects.sliderCount)
        assertEquals(1, beatmap.hitObjects.spinnerCount)
        assertEquals(5, beatmap.hitObjects.objects.size)
        assertEquals("f84089e255b69e4d3edead28e597eb08", beatmap.md5)
    }

    @Test
    fun formatsLikeJava() {
        assertEquals("1.01", "%.2f".format(1.005))
        assertEquals("2.68", "%.2f".format(2.675))
        assertEquals("0.13", "%.2f".format(0.125))
        assertEquals("-0.00", "%.2f".format(-0.001))
        assertEquals("0.000", "%.3f".format(1.0E-5))
        assertEquals("123456789.13", "%.2f".format(123456789.125))
        assertEquals("10000000000.0", "%.1f".format(1.0E10))
        assertEquals("CS9.6", "CS%.1f".format(9.55f))
        assertEquals("x1.50|", "x%.2f|".format(1.5f))
    }

    @Test
    fun preciseRounding() {
        assertEquals(3.0f, 2.5f.preciseRoundBy(0))
        assertEquals(1.01, 1.005.preciseRoundBy(2))
        assertEquals(0.0, (-0.001).preciseRoundBy(2))
    }
}
