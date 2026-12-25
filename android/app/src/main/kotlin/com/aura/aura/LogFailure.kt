package com.aura.aura

import android.util.Log

/**
 * Notes a failure that the user does not have to know about, like `log.dart`.
 *
 * The text of an error can hold what the user wrote or the address of a file,
 * so only its kind and its place are noted.
 */
internal fun logFailure(tag: String, what: String, error: Throwable) {
    Log.w(tag, "$what: ${error.javaClass.simpleName} at ${error.stackTrace.firstOrNull()}")
}
