package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.assertEquals
import org.junit.Test

class StorageUsageTest {
    @Test fun sizesAreReadable() {
        assertEquals("0 B", StorageUsage.format(0))
        assertEquals("1023 B", StorageUsage.format(1023))
        assertEquals("1.5 KB", StorageUsage.format(1536))
        assertEquals("2.0 MB", StorageUsage.format(2 * 1048576L))
    }
}
