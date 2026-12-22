package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.time.Instant

/** Prüft die Tabelle und die Zustände gegen spec/fixtures/cache_policy.json. */
class CachePolicyTest {
    private val rules = JSONObject(
        listOf("../../spec/fixtures", "../../../spec/fixtures", "spec/fixtures").map { File(it, "cache_policy.json") }
            .first { it.isFile }.readText(Charsets.UTF_8),
    )
    private val now = Instant.parse("2026-12-21T08:00:00Z")
    private fun rows(parent: JSONObject, name: String) = parent.getJSONArray(name).let { a -> (0 until a.length()).map(a::getJSONObject) }

    @Test fun tableMatchesTheSharedRules() {
        val policies = rules.getJSONObject("policies")
        assertEquals(policies.keys().asSequence().toSet(), CachePolicy.entries.map { it.name.lowercase() }.toSet())
        CachePolicy.entries.forEach { policy ->
            val row = policies.getJSONObject(policy.name.lowercase())
            assertEquals(policy.name, row.getLong("freshMinutes") * 60, policy.freshSeconds)
            assertEquals(policy.name, if (row.isNull("prefetchMinutes")) null else row.getLong("prefetchMinutes") * 60, policy.prefetchSeconds)
        }
        assertEquals(rules.getInt("maxParallel"), CacheRules.MAX_PARALLEL)
        assertEquals(rules.getInt("timetableWeeksBefore"), CacheRules.WEEKS_BEFORE)
        assertEquals(rules.getInt("timetableWeeksAfter"), CacheRules.WEEKS_AFTER)
        assertEquals(rules.getInt("keepWeeks"), CacheRules.KEEP_WEEKS)
    }

    @Test fun freshCases() = rows(rules, "freshCases").forEach { case ->
        val policy = CachePolicy.valueOf(case.getString("policy").uppercase())
        assertEquals(case.toString(), case.getBoolean("fresh"), policy.fresh(now.minusSeconds(case.getLong("ageSeconds")), now))
    }

    @Test fun prefetchIsDueByAgeAndForClocksInTheFuture() {
        val limit = CachePolicy.TIMETABLE.prefetchSeconds!!
        assertEquals(true, CachePolicy.TIMETABLE.prefetchDue(null, now))
        assertEquals(false, CachePolicy.TIMETABLE.prefetchDue(now.minusSeconds(limit - 1), now))
        assertEquals(true, CachePolicy.TIMETABLE.prefetchDue(now.minusSeconds(limit), now))
        assertEquals(true, CachePolicy.TIMETABLE.prefetchDue(now.plusSeconds(60), now))
        assertEquals(false, CachePolicy.FOREIGN.prefetchDue(null, now))
    }

    @Test fun stateCases() = rows(rules, "stateCases").forEach { case ->
        val failure = if (case.isNull("failure")) null else LoadFailure.valueOf(case.getString("failure").uppercase())
        val expected = case.getString("state").replace(Regex("[A-Z]")) { "_" + it.value }.uppercase()
        assertEquals(case.toString(), LoadState.valueOf(expected), LoadState.of(case.getBoolean("saved"), case.getBoolean("loading"), failure))
    }

    @Test fun filePrefetchCases() {
        val files = rules.getJSONObject("filePrefetch")
        val values = files.getJSONArray("values").let { a -> (0 until a.length()).map(a::getString) }
        assertEquals(values, FilePrefetch.entries.map { it.id })
        assertEquals(files.getString("defaultMobile"), FilePrefetch.DEFAULT.id)
        assertEquals(files.getInt("limitMb"), FilePrefetch.DEFAULT_LIMIT_MB)
        rows(files, "cases").forEach { case ->
            assertEquals(case.toString(), case.getBoolean("allowed"), FilePrefetch.of(case.getString("setting")).allowed(case.getBoolean("metered")))
        }
        assertEquals(FilePrefetch.DEFAULT, FilePrefetch.of("unknown"))
    }
}
