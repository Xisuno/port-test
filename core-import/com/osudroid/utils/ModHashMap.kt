package com.osudroid.utils

import com.osudroid.compat.format
import com.osudroid.mods.*
import kotlin.jvm.JvmOverloads
import kotlin.reflect.KClass
import kotlinx.atomicfu.locks.reentrantLock
import kotlinx.atomicfu.locks.withLock
import kotlinx.serialization.SerializationException

/**
 * A thread-safe map of [Mod]s keyed by their type, with additional functionalities.
 *
 * Unlike the JVM original this does not extend `ConcurrentHashMap`: single operations are synchronized, and
 * [keys], [values] and [entries] return snapshots, so changing them does not change this [ModHashMap].
 */
open class ModHashMap() {
    private val lock = reentrantLock()
    private val map = LinkedHashMap<KClass<out Mod>, Mod>()

    constructor(mods: Iterable<Mod>?) : this() {
        mods?.forEach { put(it) }
    }

    /**
     * Copies a map of [Mod]s without removing incompatible [Mod]s, like the `ConcurrentHashMap` copy constructor.
     */
    constructor(mods: Map<out KClass<out Mod>, Mod>) : this() {
        map.putAll(mods)
    }

    val size: Int get() = lock.withLock { map.size }

    fun isEmpty() = size == 0

    fun isNotEmpty() = !isEmpty()

    val keys: Set<KClass<out Mod>> get() = lock.withLock { LinkedHashSet(map.keys) }

    val values: Collection<Mod> get() = lock.withLock { ArrayList(map.values) }

    val entries: Set<Map.Entry<KClass<out Mod>, Mod>> get() = lock.withLock { LinkedHashMap(map).entries }

    operator fun iterator(): Iterator<Map.Entry<KClass<out Mod>, Mod>> = entries.iterator()

    /**
     * Inserts the specified [Mod] into this [ModHashMap].
     *
     * Do note that this method will remove any [Mod]s that are incompatible with the specified [Mod].
     *
     * @param mod The [Mod] to insert.
     * @return The [Mod] instance that was previously in this [ModHashMap], or `null` if there was no such [Mod].
     */
    @Suppress("UNCHECKED_CAST")
    fun <T : Mod> put(mod: T) = put(mod::class, mod) as? T

    /**
     * Inserts a new instance of the specified [Mod] type into this [ModHashMap].
     *
     * Do note that this method will remove any [Mod]s that are incompatible with the new [Mod].
     *
     * @param mod The [Mod] type to insert.
     * @return The [Mod] instance that was previously in this [ModHashMap], or `null` if there was no such [Mod].
     */
    @Suppress("UNCHECKED_CAST")
    fun <T : Mod> put(mod: KClass<out T>) = put(mod, mod.createInstance()) as? T

    /**
     * Inserts [value] under [key], removing every [Mod] that is incompatible with it.
     *
     * @throws IllegalArgumentException If [key] is not the type of [value].
     */
    fun put(key: KClass<out Mod>, value: Mod): Mod? {
        // Ensure the mod class corresponds to the mod itself.
        if (key != value::class) {
            throw IllegalArgumentException("The key class must correspond to the value class.")
        }

        return lock.withLock {
            // Both directions are checked since isCompatibleWith is not guaranteed to be symmetric.
            val incompatible = map.filterValues { !value.isCompatibleWith(it) || !it.isCompatibleWith(value) }.keys
            incompatible.forEach { map.remove(it) }

            map.put(key, value)
        }
    }

    operator fun set(key: KClass<out Mod>, value: Mod) {
        put(key, value)
    }

    fun putAll(mods: Map<out KClass<out Mod>, Mod>) {
        for ((k, v) in mods) {
            put(k, v)
        }
    }

    fun clear() = lock.withLock { map.clear() }

    fun containsKey(key: KClass<out Mod>) = lock.withLock { map.containsKey(key) }

    /**
     * Checks if this [ModHashMap] contains a [Mod] of the specified type.
     */
    operator fun contains(key: KClass<out Mod>) = containsKey(key)

    /**
     * Checks if this [ModHashMap] contains a [Mod].
     *
     * Unlike the other [contains] method, this checks for both the type and the instance of the [Mod].
     */
    operator fun contains(value: Mod) = value::class in this && this[value::class] == value

    /**
     * Gets a [Mod] of the specified type from this [ModHashMap], or `null` if no such [Mod] exists.
     */
    @Suppress("UNCHECKED_CAST")
    operator fun <T : Mod> get(key: KClass<out T>) = lock.withLock { map[key] } as? T

    inline fun <reified T : Mod> ofType() = get(T::class)

    @Suppress("UNCHECKED_CAST")
    fun <T : Mod> remove(mod: T) = if (this[mod::class] == mod) remove(mod::class) as? T else null

    @Suppress("UNCHECKED_CAST")
    fun <T : Mod> remove(key: KClass<out T>) = lock.withLock { map.remove(key) } as? T

    @JvmOverloads
    @Throws(SerializationException::class)
    fun serializeMods(includeNonUserPlayable: Boolean = true, includeIrrelevantMods: Boolean = false) =
        values.serialize(includeNonUserPlayable, includeIrrelevantMods)

    /**
     * Converts the container [Mod]s in this [ModHashMap] to their [String] representative.
     */
    fun getContainerModString() = buildString {
        val difficultyAdjust = ofType<ModDifficultyAdjust>()
        val customSpeed = ofType<ModCustomSpeed>()
        val flashlight = ofType<ModFlashlight>()

        if (difficultyAdjust == null && customSpeed == null && flashlight == null) {
            return@buildString
        }

        if (customSpeed != null) {
            append("x%.2f|".format(customSpeed.trackRateMultiplier))
        }

        difficultyAdjust?.let {
            if (it.ar != null) {
                append("AR%.1f|".format(it.ar))
            }

            if (it.od != null) {
                append("OD%.1f|".format(it.od))
            }

            if (it.cs != null) {
                append("CS%.1f|".format(it.cs))
            }

            if (it.hp != null) {
                append("HP%.1f|".format(it.hp))
            }
        }

        if (flashlight != null && flashlight.followDelay != ModFlashlight.DEFAULT_FOLLOW_DELAY) {
            append("FLD%.2f|".format(flashlight.followDelay))
        }
    }.substringBeforeLast('|')

    override fun equals(other: Any?): Boolean {
        if (other === this) {
            return true
        }

        if (other !is ModHashMap) {
            return false
        }

        if (size != other.size) {
            return false
        }

        for ((k, v) in this) {
            if (v != other[k]) {
                return false
            }
        }

        return true
    }

    override fun hashCode(): Int {
        var result = 0

        for ((_, v) in this) {
            result = 31 * result + v.hashCode()
        }

        return result
    }

    /**
     * Converts this [ModHashMap] to its legacy mod string representation.
     */
    fun toLegacyModString() = buildString {
        modStringOrder.forEach {
            if (it::class in this@ModHashMap) {
                for ((k, v) in LegacyModConverter.legacyStorableMods) {
                    if (v.isInstance(this@ModHashMap[it::class])) {
                        append(k)
                        break
                    }
                }
            }
        }

        append('|')
        append(getContainerModString())
    }

    /**
     * Converts this [ModHashMap] to a string representation that can be used to display [Mod]s to the user.
     *
     * @param includeNonUserPlayable Whether to include non-user-playable [Mod]s in the string representation.
     * @return The string representation of the [Mod]s in this [ModHashMap].
     */
    @JvmOverloads
    fun toDisplayModString(includeNonUserPlayable: Boolean = true) = buildString {
        modStringOrder.forEach {
            if (!includeNonUserPlayable && !it.isUserPlayable) {
                return@forEach
            }

            if (it::class in this@ModHashMap) {
                append(this@ModHashMap[it::class]!!.toString() + ",")
            }
        }

        if (isEmpty()) {
            append('-')
        } else {
            deleteAt(length - 1)
        }
    }

    /**
     * Creates a deep copy of this [ModHashMap] and all [Mod]s inside of this [ModHashMap].
     */
    fun deepCopy() = ModHashMap().also {
        for ((k, v) in this) {
            it[k] = v.deepCopy()
        }
    }

    companion object {
        /**
         * The order in which mods should be displayed.
         *
         * This is intentionally kept to keep the order consistent with what players are used to.
         */
        private val modStringOrder = arrayOf(
            ModAutoplay(),
            ModRelax(),
            ModAutopilot(),
            ModEasy(),
            ModNoFail(),
            ModHardRock(),
            ModDifficultyAdjust(),
            ModMirror(),
            ModRandom(),
            ModHidden(),
            ModApproachDifferent(),
            ModFreezeFrame(),
            ModTraceable(),
            ModFlashlight(),
            ModDoubleTime(),
            ModNightCore(),
            ModHalfTime(),
            ModCustomSpeed(),
            ModWindDown(),
            ModWindUp(),
            ModPrecise(),
            ModReallyEasy(),
            ModPerfect(),
            ModSuddenDeath(),
            ModMuted(),
            ModSynesthesia(),
            ModScoreV2(),
            ModReplayV6()
        )
    }
}