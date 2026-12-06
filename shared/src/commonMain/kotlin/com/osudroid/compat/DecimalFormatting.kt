package com.osudroid.compat

/**
 * Rounds the decimal expansion of [repr] (as produced by [Double.toString] or [Float.toString]) to [scale] decimal
 * places using half-up rounding, the same way `BigDecimal(repr).setScale(scale, RoundingMode.HALF_UP)` does on the JVM.
 *
 * @param repr A decimal number, optionally with sign and an `E` exponent. Must be finite.
 * @param scale The number of decimal places to keep. Must be non-negative.
 * @param keepNegativeZero Whether a negative value that rounds to zero keeps its minus sign (`String.format` does,
 * `BigDecimal` does not).
 * @return The rounded value as a plain decimal string without an exponent.
 */
internal fun roundDecimalHalfUp(repr: String, scale: Int, keepNegativeZero: Boolean): String {
    require(scale >= 0) { "Scale must be non-negative" }

    var s = repr.trim()
    val negative = s.startsWith("-")
    if (negative || s.startsWith("+")) s = s.substring(1)

    val ePos = s.indexOfFirst { it == 'e' || it == 'E' }
    val mantissa = if (ePos >= 0) s.substring(0, ePos) else s
    val exponent = if (ePos >= 0) s.substring(ePos + 1).toInt() else 0

    val dot = mantissa.indexOf('.')
    val intDigits = if (dot >= 0) mantissa.substring(0, dot) else mantissa
    val fracDigits = if (dot >= 0) mantissa.substring(dot + 1) else ""

    var digits = intDigits + fracDigits
    var point = intDigits.length + exponent

    if (point < 0) {
        digits = "0".repeat(-point) + digits
        point = 0
    }

    if (point > digits.length) {
        digits += "0".repeat(point - digits.length)
    }

    val intPart = digits.substring(0, point)
    val fracPart = digits.substring(point)

    var kept: String
    var roundUp = false

    if (fracPart.length <= scale) {
        kept = intPart + fracPart.padEnd(scale, '0')
    } else {
        kept = intPart + fracPart.substring(0, scale)
        roundUp = fracPart[scale] >= '5'
    }

    if (roundUp) {
        val chars = kept.toCharArray()
        var i = chars.size - 1

        while (i >= 0) {
            if (chars[i] == '9') {
                chars[i] = '0'
                i--
            } else {
                chars[i] = chars[i] + 1
                break
            }
        }

        kept = if (i < 0) "1" + chars.concatToString() else chars.concatToString()
    }

    val intLength = kept.length - scale
    val ip = kept.substring(0, intLength).trimStart('0').ifEmpty { "0" }
    val fp = kept.substring(intLength)
    val body = if (scale > 0) "$ip.$fp" else ip

    val isZero = body.all { it == '0' || it == '.' }

    return if (negative && (keepNegativeZero || !isZero)) "-$body" else body
}

/**
 * Formats this [Double] with a fixed number of decimal places, like `%.Nf` in Java's `String.format` (half-up
 * rounding of the shortest decimal representation).
 */
fun Double.formatFixed(precision: Int): String = when {
    isNaN() -> "NaN"
    isInfinite() -> if (this > 0) "Infinity" else "-Infinity"
    else -> roundDecimalHalfUp(toString(), precision, keepNegativeZero = true)
}

/**
 * A subset of Java's `String.format` that is available on Kotlin/Native.
 *
 * Supported conversions: `%s`, `%d`, `%f`, `%%` and `%n`, with the `-` and `0` flags, a width and (for `%f`) a
 * precision. Anything else throws [IllegalArgumentException] instead of silently producing wrong output.
 * [Float] arguments are widened to [Double] before formatting, as Java does.
 */
fun String.format(vararg args: Any?): String {
    val out = StringBuilder()
    var argIndex = 0
    var i = 0

    fun nextArg(): Any? {
        require(argIndex < args.size) { "Missing format argument for \"$this\"" }
        return args[argIndex++]
    }

    while (i < length) {
        val c = this[i]

        if (c != '%') {
            out.append(c)
            i++
            continue
        }

        i++
        require(i < length) { "Format string \"$this\" ends with '%'" }

        var leftAlign = false
        var zeroPad = false

        while (i < length && (this[i] == '-' || this[i] == '0')) {
            if (this[i] == '-') leftAlign = true else zeroPad = true
            i++
        }

        var width = 0

        while (i < length && this[i].isDigit()) {
            width = width * 10 + (this[i] - '0')
            i++
        }

        var precision = -1

        if (i < length && this[i] == '.') {
            i++
            precision = 0

            while (i < length && this[i].isDigit()) {
                precision = precision * 10 + (this[i] - '0')
                i++
            }
        }

        require(i < length) { "Incomplete format specifier in \"$this\"" }

        val conversion = this[i++]
        var numeric = false

        val text = when (conversion) {
            '%' -> "%"
            'n' -> "\n"
            's' -> nextArg().toString()
            'd' -> {
                numeric = true
                when (val arg = nextArg()) {
                    is Int, is Long, is Short, is Byte -> arg.toString()
                    else -> throw IllegalArgumentException("%d expects an integer, got $arg")
                }
            }
            'f' -> {
                numeric = true
                when (val arg = nextArg()) {
                    is Double -> arg.formatFixed(if (precision < 0) 6 else precision)
                    is Float -> arg.toDouble().formatFixed(if (precision < 0) 6 else precision)
                    else -> throw IllegalArgumentException("%f expects a floating point number, got $arg")
                }
            }
            else -> throw IllegalArgumentException("Unsupported conversion '%$conversion' in \"$this\"")
        }

        if (text.length >= width) {
            out.append(text)
        } else if (leftAlign) {
            out.append(text.padEnd(width, ' '))
        } else if (zeroPad && numeric) {
            val signLength = if (text.startsWith("-")) 1 else 0
            out.append(text.substring(0, signLength))
            out.append(text.substring(signLength).padStart(width - signLength, '0'))
        } else {
            out.append(text.padStart(width, ' '))
        }
    }

    return out.toString()
}
