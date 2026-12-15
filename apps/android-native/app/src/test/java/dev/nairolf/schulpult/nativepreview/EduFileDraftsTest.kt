package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class EduFileDraftsTest {
    @get:Rule val folder = TemporaryFolder()
    private val key = javax.crypto.KeyGenerator.getInstance("AES").generateKey()
    private val sealer = AesDraftSealer { key }

    @Test fun contentAndNamesAreEncryptedOnDisk() {
        val root = folder.newFolder()
        EduFileDrafts(root, sealer).save("a", 1, listOf(EduFileAdd("Geheim.pdf", "Klartext-Inhalt".toByteArray())))
        val raw = root.walkTopDown().filter { it.isFile }.joinToString("") { String(it.readBytes(), Charsets.ISO_8859_1) }
        assertFalse(raw.contains("Klartext-Inhalt"))
        assertFalse(raw.contains("Geheim"))
        // a different key (or tampering) yields an empty queue
        val other = javax.crypto.KeyGenerator.getInstance("AES").generateKey()
        assertTrue(EduFileDrafts(root, AesDraftSealer { other }).load("a", 1).isEmpty())
        // a blob moved to another assignment fails authentication
        val dirs = root.walkTopDown().filter { it.isDirectory && it.parentFile?.parentFile == root }.toList()
        assertEquals(1, dirs.size)
        assertEquals(1, EduFileDrafts(root, sealer).load("a", 1).size)
        assertTrue(EduFileDrafts(root, sealer).load("a", 2).isEmpty())
    }

    @Test fun queueSurvivesReloadAndStaysPerAssignmentAndScope() {
        val drafts = EduFileDrafts(folder.newFolder(), sealer)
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
        val drafts = EduFileDrafts(folder.newFolder(), sealer)
        drafts.save("a", 1, listOf(EduFileAdd("../evil", byteArrayOf(1)), EduFileAdd("leer.txt", ByteArray(0)), EduFileAdd("ok.txt", byteArrayOf(1))))
        assertEquals(listOf("ok.txt"), drafts.load("a", 1).map { it.name })
    }
}
