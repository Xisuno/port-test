package com.osudroid.difficulty.calculator

import kotlin.jvm.JvmField
import com.osudroid.replay.SliderCheesePenalty

/**
 * A class for specifying parameters for osu!droid performance calculation.
 */
class DroidPerformanceCalculationParameters : PerformanceCalculationParameters() {
    /**
     * The tap penalty to apply for penalized scores.
     */
    @JvmField
    var tapPenalty = 1.0

    /**
     * The slider cheese penalties to apply for penalized scores.
     */
    @JvmField
    var sliderCheesePenalty = SliderCheesePenalty()

    /**
     * The total score achieved.
     */
    @JvmField
    var totalScore = 0L

}