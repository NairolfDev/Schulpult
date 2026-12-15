package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class LanguageSyncTest {
    @Test fun remoteWinsTiesAndUnknownValuesSurvive() {
        val local = LanguageSync.Entry(7, "\"de\"")
        val unknown = LanguageSync.Entry(7, "\"future-language\"")
        assertEquals(unknown, LanguageSync.merge(local, unknown))
        assertEquals(LanguageSync.Language.de, LanguageSync.language(unknown, LanguageSync.Language.de))
        assertNull(LanguageSync.commit("doc", JSONObject(), unknown, unknown))
    }
    @Test fun failedAttemptRetainsOriginalPendingTimestamp() {
        val state = LanguageSync.State()
        assertEquals(LanguageSync.Entry(0, "\"de\""), state.prepare(LanguageSync.Language.de, 100))
        state.finish(LanguageSync.Entry(10, "\"de\""), LanguageSync.Language.de)
        assertEquals(LanguageSync.Entry(200, "\"en\""), state.prepare(LanguageSync.Language.en, 200))
        assertEquals(LanguageSync.Entry(200, "\"en\""), state.prepare(LanguageSync.Language.en, 500))
    }
    @Test fun targetedCommitUsesPreconditionAndReadsWireValue() {
        val doc = JSONObject("""{"updateTime":"stamp","fields":{"other":{"stringValue":"keep"},"languageCode":{"mapValue":{"fields":{"t":{"integerValue":"12"},"v":{"stringValue":"\"en\""}}}}}}""")
        assertEquals(LanguageSync.Entry(12, "\"en\""), LanguageSync.read(doc))
        val body = LanguageSync.commit("doc", doc, LanguageSync.Entry(13, "\"de\""), LanguageSync.read(doc))!!
        val write = body.getJSONArray("writes").getJSONObject(0)
        assertEquals("stamp", write.getJSONObject("currentDocument").getString("updateTime"))
        assertEquals("`languageCode`", write.getJSONObject("updateMask").getJSONArray("fieldPaths").getString(0))
        assertEquals(1, write.getJSONObject("update").getJSONObject("fields").length())
        assertFalse(LanguageSync.commit("doc", JSONObject(), LanguageSync.Entry(0, null), null)!!.getJSONArray("writes").getJSONObject(0).getJSONObject("currentDocument").getBoolean("exists"))
    }
    @Test fun rejectsUnsafeTimestamp() {
        val doc = JSONObject("""{"fields":{"languageCode":{"mapValue":{"fields":{"t":{"integerValue":"9007199254740992"},"v":{"nullValue":null}}}}}}""")
        assertNull(LanguageSync.read(doc))
    }
}
