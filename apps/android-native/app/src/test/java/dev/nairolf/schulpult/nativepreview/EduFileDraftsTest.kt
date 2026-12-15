package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class EduFileDraftsTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun queueSurvivesReloadAndStaysPerAssignmentAndScope() {
        val drafts = EduFileDrafts(folder.newFolder())
        drafts.save("a", 1, listOf(EduFileAdd("Bericht.pdf", byteArrayOf(1, 2, 3)), EduFileAdd("bild.png", byteArrayOf(9))))
        drafts.save("a", 2, listOf(EduFileAdd("x.txt", byteArrayOf(5))))
        val loaded = drafts.load("a", 1)
        assertEquals(listOf("Bericht.pdf", "bild.png"), loaded.map { it.name })
        assertArrayEquals(byteArrayOf(1, 2, 3), loaded[0].bytes)
        assertTrue(drafts.load("b", 1).isEmpty())
        drafts.save("a", 1, emptyList())
        assertTrue(drafts.load("a", 1).isEmpty())
        assertEquals(1, drafts.load("a", 2).size)
        drafts.clearScope("a:xyz")
        assertTrue(drafts.load("a", 2).isEmpty())
    }

    @Test fun invalidFilesAreNotQueued() {
        val drafts = EduFileDrafts(folder.newFolder())
        drafts.save("a", 1, listOf(EduFileAdd("../evil", byteArrayOf(1)), EduFileAdd("leer.txt", ByteArray(0)), EduFileAdd("ok.txt", byteArrayOf(1))))
        assertEquals(listOf("ok.txt"), drafts.load("a", 1).map { it.name })
    }
}
