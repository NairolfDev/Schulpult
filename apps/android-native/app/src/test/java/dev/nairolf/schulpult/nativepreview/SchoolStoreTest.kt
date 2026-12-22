package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.yield
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.time.Instant
import java.util.concurrent.atomic.AtomicInteger

class SchoolStoreTest {
    @get:Rule val folder = TemporaryFolder()
    private var now = Instant.parse("2026-12-21T08:00:00Z")
    private fun store(root: File = folder.root) = SchoolStore(FileStorage(root), { now })
    private fun test(block: suspend kotlinx.coroutines.CoroutineScope.() -> Unit) = runBlocking { withTimeout(10_000) { block() } }

    @Test fun twoCallsShareOneRequest() = test {
        val store = store()
        val gate = CompletableDeferred<String>()
        val calls = AtomicInteger()
        val fetch: suspend () -> String = { calls.incrementAndGet(); gate.await() }
        val both = List(2) { async { store.refresh("a", "homework", CachePolicy.SCHOOL, fetch = fetch) } }
        yield()
        assertEquals(LoadState.FIRST_LOAD, store.state("a", "homework").value.state)
        gate.complete("[1]")
        assertEquals(listOf("[1]", "[1]"), both.awaitAll().map { it.snapshot?.json })
        assertEquals(1, calls.get())
    }

    @Test fun oneCallerLeavingDoesNotCancelTheOther() = test {
        val store = store()
        val gate = CompletableDeferred<String>()
        val leaving = launch { store.refresh("a", "exams", CachePolicy.SCHOOL) { gate.await() } }
        yield()
        val staying = async { store.refresh("a", "exams", CachePolicy.SCHOOL) { error("must share") } }
        yield()
        leaving.cancel()
        gate.complete("[2]")
        assertEquals("[2]", staying.await().snapshot?.json)
        assertNull(staying.await().failure)
    }

    @Test fun freshDataIsNotFetchedAgainUnlessForced() = test {
        val store = store()
        store.refresh("a", "k", CachePolicy.SCHOOL) { "1" }
        now = now.plusSeconds(299)
        assertEquals("1", store.refresh("a", "k", CachePolicy.SCHOOL) { "2" }.snapshot?.json)
        assertEquals("3", store.refresh("a", "k", CachePolicy.SCHOOL, force = true) { "3" }.snapshot?.json)
        now = now.plusSeconds(300)
        assertEquals("4", store.refresh("a", "k", CachePolicy.SCHOOL) { "4" }.snapshot?.json)
    }

    @Test fun errorKeepsTheOldStateAndItsTime() = test {
        val store = store()
        val saved = now
        store.refresh("a", "homework", CachePolicy.SCHOOL) { "[1]" }
        now = now.plusSeconds(900)
        val failed = store.refresh("a", "homework", CachePolicy.SCHOOL) { throw IOException("offline") }
        assertEquals(LoadState.CONTENT_STALE, failed.state)
        assertEquals(SchoolStore.Snapshot("[1]", saved), failed.snapshot)
        assertEquals(SchoolStore.Snapshot("[1]", saved), store().peek("a", "homework"))
        assertEquals(LoadState.FAILED, store.refresh("a", "never", CachePolicy.SCHOOL) { throw IOException("offline") }.state)
        assertEquals(LoadState.FORBIDDEN, store.refresh("a", "homework", CachePolicy.SCHOOL) { throw SchoolForbidden() }.state)
        assertEquals("[1]", store.peek("a", "homework")?.json)
        assertEquals(LoadState.CONTENT, store.refresh("a", "homework", CachePolicy.SCHOOL) { "[]" }.state)
    }

    @Test fun scopesAreSeparateAndClearRemovesOnlyOne() = test {
        val store = store()
        store.refresh("a", "messages", CachePolicy.SCHOOL) { "A" }
        store.refresh("b", "messages", CachePolicy.SCHOOL) { "B" }
        store.clear("a")
        assertNull(store.state("a", "messages").value.snapshot)
        assertNull(store().peek("a", "messages"))
        assertEquals("B", store().peek("b", "messages")?.json)
    }

    @Test fun lateResultOfAClearedProfileIsDropped() = test {
        val store = store()
        val gate = CompletableDeferred<String>()
        val late = async { store.refresh("a", "k", CachePolicy.SCHOOL) { gate.await() } }
        yield()
        store.clear("a")
        gate.complete("old profile")
        assertNull(late.await().snapshot)
        assertNull(store().peek("a", "k"))
        assertEquals("new", store.refresh("a", "k", CachePolicy.SCHOOL) { "new" }.snapshot?.json)
    }

    @Test fun corruptOrForeignEntryCountsAsMissing() = test {
        store().refresh("a", "k", CachePolicy.SCHOOL) { "ok" }
        val file = folder.root.walkTopDown().single { it.isFile }
        listOf("", "{", "broken", """{"v":9,"at":"x","data":"y"}""", """{"v":1,"at":"never","data":"y"}""").forEach {
            file.writeText(it)
            assertNull(it, store().peek("a", "k"))
        }
        assertEquals("again", store().refresh("a", "k", CachePolicy.SCHOOL) { "again" }.snapshot?.json)
    }

    @Test fun entryFromTheFutureIsNotFresh() = test {
        val store = store()
        store.refresh("a", "k", CachePolicy.MASTER) { "1" }
        now = now.minusSeconds(3600)
        assertEquals("2", store.refresh("a", "k", CachePolicy.MASTER) { "2" }.snapshot?.json)
    }

    @Test fun neverMoreThanFourRequestsAtOnce() = test {
        val store = store()
        val running = AtomicInteger(); val peak = AtomicInteger()
        (1..12).map { i ->
            async {
                store.refresh("a", "k$i", CachePolicy.SCHOOL) {
                    peak.accumulateAndGet(running.incrementAndGet(), ::maxOf)
                    kotlinx.coroutines.delay(15); running.decrementAndGet(); "$i"
                }
            }
        }.awaitAll()
        assertEquals(4, peak.get())
    }

    @Test fun afterAWriteAnOlderRunningReadIsNotEnough() = test {
        val store = store()
        val gate = CompletableDeferred<String>()
        val before = async { store.refresh("a", "submission:1", CachePolicy.EDUVIDUAL) { gate.await() } }
        yield()
        val after = async { store.refreshAfterWrite("a", "submission:1", CachePolicy.EDUVIDUAL) { "submitted" } }
        yield()
        gate.complete("draft")
        before.await()
        assertEquals("submitted", after.await().snapshot?.json)
    }

    @Test fun volatileScopesNeverReachTheDisk() = test {
        val store = store()
        store.refresh(SchoolStore.VOLATILE + "a", "k", CachePolicy.SCHOOL) { "1" }
        assertEquals("1", store.peek(SchoolStore.VOLATILE + "a", "k")?.json)
        assertEquals(emptyList<File>(), folder.root.walkTopDown().filter { it.isFile }.toList())
    }

    @Test fun oldEntriesAreMigratedWithTheirOwnTimeAndNeverOverwriteNewerOnes() = test {
        val store = store()
        val old = now.minusSeconds(86_400)
        store.adopt("a", "k", "old", old)
        assertEquals(SchoolStore.Snapshot("old", old), store().peek("a", "k"))
        store.refresh("a", "k", CachePolicy.SCHOOL) { "new" }
        store.adopt("a", "k", "old", old)
        assertEquals("new", store().peek("a", "k")?.json)
    }

    @Test fun pruneRemovesWhatIsOlderThanTheLimit() = test {
        val store = store()
        store.adopt("a", "old", "1", now.minusSeconds(100))
        store.adopt("a", "new", "2", now)
        FileStorage(folder.root).prune(now.minusSeconds(50))
        assertNull(store().peek("a", "old"))
        assertEquals("2", store().peek("a", "new")?.json)
    }
}
