package ru.nsu.ccfit.zuev.osu

/**
 * Only the settings the portable core reads. The original `Config` is Android SharedPreferences backed.
 */
object Config {
    /**
     * Width of the game viewport in pixels. Must be set by the platform layer at startup; 0 means not set yet.
     */
    var RES_WIDTH = 0

    /**
     * Height of the game viewport in pixels. Must be set by the platform layer at startup; 0 means not set yet.
     */
    var RES_HEIGHT = 0
}
