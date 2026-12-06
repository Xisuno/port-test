package ru.nsu.ccfit.zuev.osu.helper

import com.osudroid.compat.Log
import com.osudroid.compat.io.File
import com.osudroid.compat.io.IOException
import okio.FileSystem
import okio.Path.Companion.toPath

/**
 * Only the part of osu!droid's `FileUtils` that the portable core needs.
 */
object FileUtils {
    /**
     * Calculates the MD5 checksum of a file as lowercase hex. Like the original, an unreadable file is logged and
     * yields an empty string.
     */
    fun getMD5Checksum(file: File): String = try {
        FileSystem.SYSTEM.read(file.path.toPath()) { readByteString().md5().hex() }
    } catch (e: IOException) {
        Log.e("FileUtils", "getMD5Checksum ${e.message}", e)
        ""
    }
}
