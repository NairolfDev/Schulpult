package dev.nairolf.schulpult.nativepreview

/** Schlüssel der privaten Notizen wie NoteKeys in Flutter (packages/schulpult_school): L:<Datum>:<Fach>:<Beginn> und S:<FACH>. */
internal object NativeNotes {
    fun lesson(lesson: Lesson) = "L:${lesson.date}:${lesson.subject}:${lesson.start}"
    fun subject(subject: String) = "S:${subject.trim().uppercase()}"
    /** (Datum, Fach, Beginn) oder null. */
    fun parseLesson(key: String): Triple<Int, String, Int>? {
        val parts = key.split(':')
        if (parts.size != 4 || parts[0] != "L") return null
        return Triple(parts[1].toIntOrNull() ?: return null, parts[2], parts[3].toIntOrNull() ?: return null)
    }
    fun isNote(key: String) = key.startsWith("S:") && key.length > 2 || parseLesson(key) != null
}
