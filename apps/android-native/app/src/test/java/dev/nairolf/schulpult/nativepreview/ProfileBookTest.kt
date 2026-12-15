package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

class ProfileBookTest {
    private fun c(user: String, school: String = "Gym") = Credentials("https://x.example", school, user, "pw-$user")

    @Test fun addSwitchAndRemoveKeepProfilesSeparate() {
        val a = c("anna"); val b = c("ben")
        var book = ProfileBook().add(a).add(b)
        assertEquals(2, book.profiles.size)
        assertEquals("ben", book.active?.username)
        book = book.switchTo(ProfileBook.idOf(a))
        assertEquals("anna", book.active?.username)
        assertNotEquals(ProfileBook.idOf(a), ProfileBook.idOf(b))
        book = book.remove(ProfileBook.idOf(a))
        assertEquals(listOf("ben"), book.profiles.map { it.username })
        assertEquals("ben", book.active?.username)
        assertNull(book.remove(ProfileBook.idOf(b)).active)
    }

    @Test fun addingSameProfileReplacesPassword() {
        val book = ProfileBook().add(c("anna")).add(Credentials("https://x.example/", "gym", "Anna", "neu"))
        assertEquals(1, book.profiles.size)
        assertEquals("neu", book.active?.password)
    }

    @Test fun roundTripAndLegacyFormat() {
        val book = ProfileBook().add(c("anna")).add(c("ben")).switchTo(ProfileBook.idOf(c("anna")))
        val back = ProfileBook.decode(book.encode())
        assertEquals(book.activeId, back.activeId)
        assertEquals(2, back.profiles.size)
        val legacy = ProfileBook.decode("""{"server":"s","school":"g","username":"u","password":"p","secret":"q"}""")
        assertEquals("u", legacy.active?.username)
        assertEquals("q", legacy.active?.secret)
    }
}
