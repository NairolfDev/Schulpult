package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeMessagesTest {
    private val inbox = JSONArray("""[
        {"id":1,"subject":"Alt","sender":{"displayName":"Frau A"},"sentDateTime":"2026-12-01T08:00:00","isMessageRead":true,"contentPreview":"x"},
        {"id":2,"subject":"Neu","sender":"Herr B","sentDateTime":"2026-12-10T08:00:00","isMessageRead":false,"contentPreview":"<b>Hallo</b>"},
        {"subject":"ohne id"}]""")

    @Test fun inboxIsNewestFirstWithUnreadStateAndNoRowsWithoutId() {
        val rows = NativeMessages.rows(inbox)
        assertEquals(listOf(2L, 1L), rows.map { it.id })
        assertTrue(rows[0].unread); assertFalse(rows[1].unread)
        assertEquals("Frau A", rows[1].sender); assertEquals("Hallo", rows[0].preview)
    }

    @Test fun detailKeepsParagraphsAndListsAttachmentNames() {
        val d = NativeMessages.detail(JSONObject("""{"content":"<p>Eins &amp; zwei</p><p>Drei<br>vier</p>","attachments":[{"name":"plan.pdf"},{"fileName":"b.docx"},{}]}"""))!!
        assertEquals("Eins & zwei\nDrei\nvier", d.body)
        assertEquals(listOf("plan.pdf", "b.docx"), d.attachments)
        assertNull(NativeMessages.detail(JSONObject("""{"content":" "}""")))
    }

    @Test fun markReadChangesOnlyTheOpenedMessageAndNotTheOriginal() {
        val updated = NativeMessages.markRead(inbox, 2)
        assertFalse(NativeHome.unread(updated.getJSONObject(1)))
        assertTrue(NativeHome.unread(inbox.getJSONObject(1)))
        assertEquals(3, updated.length())
    }

    @Test fun webLinkOnlyForPlainHosts() {
        assertEquals("https://x.webuntis.com/WebUntis/?school=Meine+Schule#/messages", NativeMessages.webUrl("https://x.webuntis.com/", "Meine Schule"))
        assertNull(NativeMessages.webUrl("evil.com/@x", "s")); assertNull(NativeMessages.webUrl(" ", "s"))
    }
}
