package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

class ReminderRestorePolicyTest {
    @Test fun onlyFutureEnabledPendingAlarmsAreRestored() {
        assertTrue(ReminderRestorePolicy.eligible(true, true, 101, 100, 110))
        assertFalse(ReminderRestorePolicy.eligible(false, true, 101, 100, 110))
        assertFalse(ReminderRestorePolicy.eligible(true, false, 101, 100, 110))
        assertFalse(ReminderRestorePolicy.eligible(true, true, 100, 100, 110))
        assertFalse(ReminderRestorePolicy.eligible(true, true, 101, 100, 100))
    }
}
