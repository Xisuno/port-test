package com.osudroid.compat

/** `java.util.ArrayDeque.push`: inserts at the front. */
fun <T> ArrayDeque<T>.push(element: T) = addFirst(element)

/** `java.util.ArrayDeque.pop`: removes from the front, throwing [NoSuchElementException] when empty. */
fun <T> ArrayDeque<T>.pop(): T = removeFirst()
