package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.LocalDate

class WeeklyTimetableCacheTest {
    private class Memory : WeeklyTimetableCache.Storage {
        val data = mutableMapOf<String, String>()
        override fun read(key: String) = data[key]
        override fun write(key: String, value: String) { data[key] = value }
        override fun removePrefix(prefix: String) { data.keys.filter { it.startsWith(prefix) }.forEach { data.remove(it) } }
    }
    private val storage = Memory()
    private val cache = WeeklyTimetableCache(storage)
    private val user = Credentials("https://school.example", "school", "alice", "secret")
    private val week = LocalDate.parse("2026-12-07")
    private val lesson = Lesson(1, 20261207, 800, 850, "Math", "101", "A", "Mathematics", "changed")

    @Test fun weeksAndProfilesAreIsolatedAndSurviveNewCacheInstance() {
        val at = Instant.parse("2026-12-07T10:00:00Z")
        cache.save(user, week, listOf(lesson), at)
        cache.save(user, week.plusWeeks(1), emptyList(), at)
        val reopened = WeeklyTimetableCache(storage)
        assertEquals(WeeklyTimetableCache.Snapshot(listOf(lesson), at), reopened.load(user, week))
        assertEquals(emptyList<Lesson>(), reopened.load(user, week.plusWeeks(1))?.lessons)
        assertNull(reopened.load(Credentials(user.server, user.school, "bob", "secret"), week))
        assertFalse(storage.data.values.any { it.contains("secret") })
    }
    @Test fun clearingOneProfileLeavesOthersAndCorruptionIsIgnored() {
        val other = Credentials(user.server, user.school, "bob", "secret")
        cache.save(user, week, listOf(lesson))
        cache.save(other, week, listOf(lesson))
        cache.clear(user)
        assertNull(cache.load(user, week))
        assertNotNull(cache.load(other, week))
        storage.data.keys.toList().forEach { storage.data[it] = "broken" }
        assertNull(cache.load(other, week))
    }
}
