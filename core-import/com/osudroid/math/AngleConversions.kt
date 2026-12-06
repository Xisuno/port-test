@file:kotlin.jvm.JvmName("AngleConversions")

package com.osudroid.math

import kotlin.jvm.JvmName


/**
 * Converts this [Double] from degrees to radians.
 */
fun Double.toRadians() = this * kotlin.math.PI / 180

/**
 * Converts this [Float] from degrees to radians.
 */
fun Float.toRadians() = this * kotlin.math.PI.toFloat() / 180

/**
 * Converts this [Long] from degrees to radians.
 */
fun Long.toRadians() = this.toDouble().toRadians()

/**
 * Converts this [Int] from degrees to radians.
 */
fun Int.toRadians() = this.toFloat().toRadians()

/**
 * Converts this [Double] from radians to degrees.
 */
fun Double.toDegrees() = this * 180 / kotlin.math.PI

/**
 * Converts this [Float] from radians to degrees.
 */
fun Float.toDegrees() = this * 180 / kotlin.math.PI.toFloat()

/**
 * Converts this [Long] from radians to degrees.
 */
fun Long.toDegrees() = this.toDouble().toDegrees()

/**
 * Converts this [Int] from radians to degrees.
 */
fun Int.toDegrees() = this.toFloat().toDegrees()