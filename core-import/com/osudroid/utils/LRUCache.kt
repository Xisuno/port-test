package com.osudroid.utils

/**
 * An implementation of least-recently-used cache. Reading or writing an entry marks it as most recently used; once
 * the size exceeds [maxSize], the least recently used entry is evicted.
 *
 * Replaces a `LinkedHashMap` subclass (access order plus `removeEldestEntry`), which Kotlin/Native does not offer.
 * Only [get], [put] and [putAll] count as accesses.
 *
 * @param K The key of the cache.
 * @param V The value to cache.
 */
class LRUCache<K, V>(
    private val maxSize: Int,
    private val map: LinkedHashMap<K, V> = LinkedHashMap()
) : MutableMap<K, V> by map {
    override fun get(key: K): V? {
        if (!map.containsKey(key)) {
            return null
        }

        @Suppress("UNCHECKED_CAST")
        val value = map.remove(key) as V
        map[key] = value
        return value
    }

    override fun put(key: K, value: V): V? {
        val previous = map.remove(key)
        map[key] = value

        if (map.size > maxSize) {
            map.remove(map.keys.first())
        }

        return previous
    }

    override fun putAll(from: Map<out K, V>) {
        for ((key, value) in from) {
            put(key, value)
        }
    }
}
