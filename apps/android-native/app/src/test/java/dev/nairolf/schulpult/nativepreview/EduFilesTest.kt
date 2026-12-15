package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class EduFilesTest {
    private fun cfg(name: String, value: String) = """{"subtype":"assignsubmission","plugin":"file","name":"$name","value":"$value"}"""
    private fun assignment(vararg configs: String, drafts: Int = 1) =
        JSONObject("""{"submissiondrafts":$drafts,"configs":[${configs.joinToString(",")}]}""")
    private fun last(files: String? = """[{"filename":"a.pdf","filesize":3,"fileurl":"https://www.eduvidual.at/pluginfile.php/1/a.pdf"}]""", canEdit: Boolean = true) =
        JSONObject("""{"canedit":$canEdit,"submission":{"status":"draft","plugins":[{"type":"file","fileareas":[${if (files == null) "" else """{"area":"submission_files","files":$files}"""}]}]}}""")

    @Test fun tokenOnlyTravelsToEduvidualOverHttps() {
        assertEquals(
            "https://eduvidual.at/webservice/pluginfile.php/1/a.pdf?forcedownload=1&token=t",
            EduFiles.tokenFileUrl("https://eduvidual.at/pluginfile.php/1/a.pdf?forcedownload=1&token=old#x", "t"),
        )
        for (bad in listOf(
            "http://www.eduvidual.at/pluginfile.php/1/a",
            "https://evil.example/pluginfile.php/1/a",
            "https://www.eduvidual.at.evil.example/pluginfile.php/1/a",
            "https://user:pw@www.eduvidual.at/pluginfile.php/1/a",
            "https://www.eduvidual.at:8443/pluginfile.php/1/a",
            "https://www.eduvidual.at/other.php",
            "not a url",
        )) assertThrows(bad, SecurityException::class.java) { EduFiles.tokenFileUrl(bad, "t") }
    }

    @Test fun limitsComeFromTheAssignmentAndNeverExceedTheClientMaximum() {
        assertEquals(20 to 5 * 1024 * 1024, EduFiles.limits(assignment()))
        assertEquals(3 to 1000, EduFiles.limits(assignment(cfg("maxfilesubmissions", "3"), cfg("maxsubmissionsizebytes", "1000"))))
        assertEquals(20 to 5 * 1024 * 1024, EduFiles.limits(assignment(cfg("maxfilesubmissions", "99"), cfg("maxsubmissionsizebytes", "99999999"))))
    }

    @Test fun editingNeedsDraftsPluginEditRightAndFileArea() {
        val on = cfg("enabled", "1")
        val state = EduFiles.parse(assignment(on), last())!!
        assertTrue(state.editable)
        assertEquals(listOf(EduFileInfo("a.pdf", 3)), state.files)
        assertFalse(EduFiles.parse(assignment(on, drafts = 0), last())!!.editable)
        assertFalse(EduFiles.parse(assignment(on), last(canEdit = false))!!.editable)
        assertFalse(EduFiles.parse(assignment(on), last(files = null))!!.editable)
        assertNull(EduFiles.parse(assignment(cfg("enabled", "0")), last()))
        assertNull(EduFiles.parse(assignment(), last()))
    }

    @Test fun resultingFileSetFollowsTheWebRules() {
        fun add(name: String, size: Int = 1) = EduFileAdd(name, ByteArray(size))
        val kept = EduFiles.kept(listOf("a", "b", "c"), setOf("b"), listOf("c"))
        assertEquals(listOf("a"), kept)
        assertEquals(EduFiles.Problem.EMPTY, EduFiles.problem(emptyList(), emptyList(), 5, 10))
        assertNull(EduFiles.problem(emptyList(), listOf(add("neu")), 5, 10))
        assertEquals(EduFiles.Problem.TOO_MANY, EduFiles.problem(listOf("a"), listOf(add("b")), 1, 10))
        assertEquals(EduFiles.Problem.INVALID, EduFiles.problem(listOf("a"), listOf(add("a")), 5, 10))
        assertEquals(EduFiles.Problem.INVALID, EduFiles.problem(emptyList(), listOf(add("a/b")), 5, 10))
        assertEquals(EduFiles.Problem.INVALID, EduFiles.problem(emptyList(), listOf(add("a", 0)), 5, 10))
        assertEquals(EduFiles.Problem.TOO_LARGE, EduFiles.problem(emptyList(), listOf(add("a", 11)), 5, 10))
    }

    @Test fun namesAreCleanedAndValidated() {
        assertFalse(EduFiles.validName("")); assertFalse(EduFiles.validName("..")); assertFalse(EduFiles.validName("a\\b"))
        assertFalse(EduFiles.validName("x".repeat(256))); assertTrue(EduFiles.validName("Übung 1.pdf"))
        assertEquals("a_b_c.txt", EduFiles.cleanName("a/b\\c.txt"))
        assertTrue(EduFiles.validName(EduFiles.cleanName("ä".repeat(200))))
    }

    @Test fun uploadResponseMustMatchEveryFileInOrder() {
        fun item(name: String, id: Int = 55, area: String = "draft") = """{"component":"user","filearea":"$area","itemid":$id,"filename":"$name"}"""
        assertEquals(55L, EduFiles.uploadItem(JSONArray("[${item("a")},${item("b")}]"), listOf("a", "b")))
        assertNull(EduFiles.uploadItem(JSONArray("[${item("a")}]"), listOf("a", "b")))
        assertNull(EduFiles.uploadItem(JSONArray("[${item("b")},${item("a")}]"), listOf("a", "b")))
        assertNull(EduFiles.uploadItem(JSONArray("[${item("a")},${item("b", id = 56)}]"), listOf("a", "b")))
        assertNull(EduFiles.uploadItem(JSONArray("[${item("a", area = "content")}]"), listOf("a")))
        assertNull(EduFiles.uploadItem(JSONObject("""{"exception":"x"}"""), listOf("a")))
        assertNull(EduFiles.uploadItem(JSONArray("[${item("a", id = 0)}]"), listOf("a")))
    }

    @Test fun confirmationComparesNamesAndSizesIgnoringOrder() {
        val a = listOf(EduFileInfo("a", 1), EduFileInfo("b", 2))
        assertTrue(EduFiles.sameFiles(a, a.reversed()))
        assertFalse(EduFiles.sameFiles(a, listOf(EduFileInfo("a", 1), EduFileInfo("b", 3))))
        assertFalse(EduFiles.sameFiles(a, null))
    }

    @Test fun stateParsingKeepsDownloadAddressesOutOfTheState() {
        val files = EduFiles.remote(last())!!
        assertEquals("https://www.eduvidual.at/pluginfile.php/1/a.pdf", files.single().url)
        assertFalse(EduFiles.parse(assignment(cfg("enabled", "1")), last())!!.toString().contains("pluginfile"))
    }

    @Test fun materialFilesCarryAddressSizeAndNameOnlyFromTheLiveResponse() {
        val sections = JSONArray("""[{"name":"Woche 1","modules":[
            {"id":5,"modname":"resource","name":"Skript","contents":[{"type":"file","filename":"skript.pdf","filesize":1200,"fileurl":"https://www.eduvidual.at/pluginfile.php/1/skript.pdf","timemodified":10}]},
            {"id":6,"modname":"url","name":"Link"}]}]""")
        val items = EduvidualActivities.materials(sections)
        val file = items.first { it.module == 5L }
        assertEquals("https://www.eduvidual.at/pluginfile.php/1/skript.pdf", file.fileUrl)
        assertEquals(1200L, file.size); assertEquals("skript.pdf", file.fileName)
        assertTrue(EduFiles.canDownload(file.fileUrl, file.size))
        val link = items.first { it.module == 6L }
        assertFalse(EduFiles.canDownload(link.fileUrl, link.size))
    }

    @Test fun materialDownloadHasASizeLimitAndSafeNames() {
        assertTrue(EduFiles.canDownload("u", EduFiles.MATERIAL_MAX_BYTES))
        assertFalse(EduFiles.canDownload("u", EduFiles.MATERIAL_MAX_BYTES + 1))
        assertFalse(EduFiles.canDownload("u", -1))
        assertEquals("a_b.pdf", EduFiles.saveName("a/b.pdf"))
        assertEquals("datei", EduFiles.saveName("  "))
    }
}
