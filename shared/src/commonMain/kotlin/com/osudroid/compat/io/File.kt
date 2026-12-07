package com.osudroid.compat.io

import okio.FileSystem
import okio.Path.Companion.toPath
import okio.Source

typealias IOException = okio.IOException

/**
 * Minimal replacement for `java.io.File`, backed by okio's [FileSystem.SYSTEM]. Only the members the imported
 * osu!droid code needs exist.
 */
class File(val path: String) {
    val name: String get() = path.toPath().name

    val nameWithoutExtension: String get() = name.substringBeforeLast('.')

    fun exists(): Boolean = FileSystem.SYSTEM.exists(path.toPath())

    override fun toString() = path
}

/** Opens [File] for reading. Throws [IOException] if it cannot be opened. */
fun File.source(): Source = FileSystem.SYSTEM.source(path.toPath())

/**
 * `use` for okio's [okio.Closeable] (okio keeps its own multiplatform version internal). Closes the resource whether
 * or not [block] throws; an exception from `close` after a failed [block] is added as suppressed.
 */
inline fun <T : okio.Closeable?, R> T.use(block: (T) -> R): R {
    var failure: Throwable? = null

    try {
        return block(this)
    } catch (e: Throwable) {
        failure = e
        throw e
    } finally {
        try {
            this?.close()
        } catch (closeFailure: Throwable) {
            if (failure == null) throw closeFailure else failure.addSuppressed(closeFailure)
        }
    }
}
