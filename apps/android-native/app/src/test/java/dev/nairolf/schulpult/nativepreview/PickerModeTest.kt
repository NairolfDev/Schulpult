package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.assertEquals
import org.junit.Test

class PickerModeTest {
    @Test fun freshInstallAsksOnceBeforeTheLogin() {
        assertEquals(PickerMode.FIRST_START, pickerMode(lookChosen = false, hasSession = false, opened = false))
        // Nach „Diesen nehmen“: weder vor noch nach der Anmeldung noch bei einem weiteren Profil.
        assertEquals(PickerMode.NONE, pickerMode(lookChosen = true, hasSession = false, opened = false))
        assertEquals(PickerMode.NONE, pickerMode(lookChosen = true, hasSession = true, opened = false))
    }

    @Test fun updateWithLoginAsksOnceAndCanBeClosed() {
        assertEquals(PickerMode.CLOSABLE, pickerMode(lookChosen = false, hasSession = true, opened = false))
        assertEquals(PickerMode.NONE, pickerMode(lookChosen = true, hasSession = true, opened = false))
    }

    @Test fun settingsOpenItAgain() = assertEquals(PickerMode.CLOSABLE, pickerMode(lookChosen = true, hasSession = true, opened = true))
}
