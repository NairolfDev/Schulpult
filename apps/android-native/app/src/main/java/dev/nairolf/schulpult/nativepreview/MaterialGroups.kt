package dev.nairolf.schulpult.nativepreview

import java.util.Locale

/** Groups course materials by school subject, like subjectCodeFor in the Flutter app. */
internal object MaterialGroups {
    class Group(val label: String, val courses: List<Pair<SchoolEntry, List<EduvidualItem>>>)

    private val sj = Regex("^SJ\\s*(\\d{2})\\s*/\\s*(\\d{2})\\s+(\\S+)\\s+(.+)$")
    private val splitter = Regex("[\\s\\-_/,()]+")
    private val longSplitter = Regex("[\\s\\-_/,.()]+")

    fun courseRest(name: String) = sj.matchEntire(name.trim())?.groupValues?.get(4)?.trim() ?: name

    /** [longNames] maps upper-case WebUntis codes to long names. */
    fun subjectCode(courseName: String, longNames: Map<String, String>): String? {
        if (longNames.isEmpty()) return null
        val words = courseRest(courseName).split(splitter).filter { it.isNotEmpty() }
        val first = words.firstOrNull().orEmpty()
        if (first.uppercase() in longNames) return first.uppercase()
        words.drop(1).firstOrNull { it.length >= 3 && it.uppercase() in longNames }?.let { return it.uppercase() }
        val lower = courseName.lowercase()
        val firstLower = first.lowercase()
        for ((code, name) in longNames) {
            val long = name.trim().lowercase()
            if (long.length < 4) continue
            if (Regex("(^|[^a-zäöüß])${Regex.escape(long)}($|[^a-zäöüß])").containsMatchIn(lower)) return code
            val longFirst = long.split(longSplitter).first()
            if (longFirst.length >= 4 && longFirst == firstLower) return code
        }
        return null
    }

    /** Courses without a known subject keep their own (shortened) name. Groups are sorted by label. */
    fun group(materials: List<Pair<SchoolEntry, List<EduvidualItem>>>, longNames: Map<String, String>): List<Group> {
        val rows = materials.filter { it.second.isNotEmpty() }.groupBy { (course, _) ->
            subjectCode(course.title, longNames)?.let { longNames[it]?.ifBlank { null } ?: it } ?: courseRest(course.title)
        }
        return rows.map { Group(it.key, it.value) }.sortedBy { it.label.lowercase(Locale.ROOT) }
    }
}
