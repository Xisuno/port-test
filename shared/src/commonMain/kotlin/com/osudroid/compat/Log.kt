package com.osudroid.compat

/**
 * Minimal replacement for `android.util.Log` that writes to standard output.
 */
object Log {
    fun v(tag: String, msg: String, tr: Throwable? = null) = print("V", tag, msg, tr)
    fun d(tag: String, msg: String, tr: Throwable? = null) = print("D", tag, msg, tr)
    fun i(tag: String, msg: String, tr: Throwable? = null) = print("I", tag, msg, tr)
    fun w(tag: String, msg: String, tr: Throwable? = null) = print("W", tag, msg, tr)
    fun e(tag: String, msg: String, tr: Throwable? = null) = print("E", tag, msg, tr)

    private fun print(level: String, tag: String, msg: String, tr: Throwable?) {
        println("$level/$tag: $msg")
        tr?.printStackTrace()
    }
}
