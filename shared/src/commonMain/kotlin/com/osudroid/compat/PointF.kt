package com.osudroid.compat

/**
 * Minimal replacement for `android.graphics.PointF`.
 */
class PointF(var x: Float = 0f, var y: Float = 0f) {
    fun set(x: Float, y: Float) {
        this.x = x
        this.y = y
    }

    override fun equals(other: Any?) = other is PointF && other.x == x && other.y == y

    override fun hashCode() = 31 * x.hashCode() + y.hashCode()

    override fun toString() = "PointF($x, $y)"
}
