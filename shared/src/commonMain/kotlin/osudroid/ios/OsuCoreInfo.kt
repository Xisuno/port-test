package osudroid.ios

object OsuCoreInfo {
    fun describe(): String = "osu!droid core (Kotlin Multiplatform), iOS build, core import: " +
        if (CORE_IMPORTED) "enabled" else "not yet enabled"

    // Flipped to true in a later step once the imported core compiles for iOS.
    private const val CORE_IMPORTED = false
}
