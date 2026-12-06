package ru.nsu.ccfit.zuev.osu

/**
 * Only the constants the portable core needs. Unlike the original (Java static finals evaluated once when the class
 * loads), the viewport dependent values here follow [Config.RES_HEIGHT] each time they are read.
 */
object Constants {
    const val MAP_WIDTH = 512
    const val MAP_HEIGHT = 384

    val MAP_ACTUAL_HEIGHT: Int get() = (Config.RES_HEIGHT * 0.8f).toInt()
    val MAP_ACTUAL_WIDTH: Int get() = MAP_ACTUAL_HEIGHT / 3 * 4
}
