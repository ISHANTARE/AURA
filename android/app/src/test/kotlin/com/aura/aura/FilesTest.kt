package com.aura.aura

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** What is left of a backup that could not be saved must not look like one. */
class FilesTest {

    private val backup = """{"items": []}""".toByteArray()

    @Test
    fun `an empty file and the beginning of a backup are unfinished`() {
        assertTrue(isUnfinished(ByteArray(0), backup))
        assertTrue(isUnfinished(backup.copyOf(5), backup))
        assertTrue(isUnfinished(ByteArray(0), ByteArray(0)))
    }

    @Test
    fun `an older backup and a whole one stay`() {
        assertFalse(isUnfinished("""{"old": []}""".toByteArray(), backup))
        assertFalse(isUnfinished(backup, backup))
        assertFalse(isUnfinished(backup + 1, backup))
        // Nothing was written, so whatever is there is older.
        assertFalse(isUnfinished(backup, ByteArray(0)))
    }
}
