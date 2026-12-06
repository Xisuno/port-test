@file:kotlin.jvm.JvmName("Execution")

package com.osudroid.utils

import kotlin.jvm.JvmName
import kotlin.time.Duration.Companion.milliseconds
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Runnable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * A [Runnable] intended specifically for Java interoperability with Kotlin coroutines.
 */
interface CoroutineRunnable {
    operator fun invoke(scope: CoroutineScope)
}

/**
 * Scope used for fire-and-forget coroutines launched through [async] and [delayed].
 */
private val executionScope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

// Lots of overloads here, but they are necessary for Java interoperability...

/**
 * Run a task on asynchronous using [executionScope].
 */
fun async(block: Runnable) = executionScope.launch { block.run() }

/**
 * Run a task on asynchronous using [executionScope].
 */
fun async(block: CoroutineScope.() -> Unit) = executionScope.launch(block = block)

/**
 * Run a task on asynchronous using [executionScope].
 */
fun async(block: CoroutineRunnable) = executionScope.launch { block(this) }


/**
 * Run a block of code ignoring any exceptions.
 */
fun runSafe(block: Runnable) = try {
    block.run()
} catch (e: Exception) {
    e.printStackTrace()
}


/**
 * Run a delayed task on asynchronous using [executionScope].
 */
fun delayed(time: Long, block: Runnable) = executionScope.launch {
    delay(time.milliseconds)
    block.run()
}

/**
 * Run a delayed task on asynchronous using [executionScope].
 */
fun delayed(time: Long, block: CoroutineScope.() -> Unit) = executionScope.launch {
    delay(time.milliseconds)
    block()
}

/**
 * Run a delayed task on asynchronous using [executionScope].
 */
fun delayed(time: Long, block: CoroutineRunnable) = executionScope.launch {
    delay(time.milliseconds)
    block(this)
}
