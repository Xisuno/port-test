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
