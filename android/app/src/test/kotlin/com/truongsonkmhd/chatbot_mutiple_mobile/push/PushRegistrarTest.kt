package com.truongsonkmhd.chatbot_mutiple_mobile.push

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PushRegistrarTest {
    private class Store : PushStore {
        override var current: Registration? = null

        override fun replace(next: Registration?) {
            current = next
        }
    }

    private val store = Store()
    private val syncs = mutableListOf<Registration?>()
    private val timers = mutableListOf<() -> Unit>()
    private val changes = mutableListOf<String>()
    private var instances = 0

    private fun create() = PushRegistrar(
        store = store,
        gateway = object : PushGateway {
            override fun sync(next: Registration?) {
                syncs += next
            }
        },
        timer = PushTimer { _, action ->
            timers += action
            val cancel: () -> Unit = { timers -= action }
            cancel
        },
        newInstance = { "i${++instances}" },
        onTokenChanged = { changes += it },
    )

    private val registrar = create()

    private fun PushRegistrar.endpoint(instance: String, id: String = "a") =
        onEndpoint(instance, "https://fcm.googleapis.com/fcm/send/$id", "pub", "auth")

    private fun token(id: String = "a") = PushResult.Token(
        PushToken.build("https://fcm.googleapis.com/fcm/send/$id", "pub", "auth")!!,
    )

    private val retry = PushResult.Failed(canRetry = true)

    private fun PushRegistrar.start(key: String = "k"): MutableList<PushResult> {
        val results = mutableListOf<PushResult>()
        register(key) { results += it }
        return results
    }

    private fun receiving(instance: String): Boolean {
        var ran = false
        registrar.ifReceiving(instance) { ran = true }
        return ran
    }

    @Test
    fun `dang ky xong tra ma mot lan`() {
        val results = registrar.start()
        registrar.endpoint("i1")
        registrar.endpoint("i1")
        assertEquals(listOf<PushResult>(token()), results)
        assertTrue(timers.isEmpty())
        assertTrue(changes.isEmpty())
        assertTrue(store.current!!.confirmed)
    }

    @Test
    fun `hai lan goi cung khoa dung chung mot lan dang ky`() {
        val first = registrar.start()
        val second = registrar.start()
        assertEquals(1, syncs.size)
        registrar.endpoint("i1")
        assertEquals(first, second)
        assertEquals(1, first.size)
    }

    @Test
    fun `doi khoa giua chung thi lan cu hong va ma cu bi bo`() {
        val first = registrar.start("k1")
        val second = registrar.start("k2")
        assertEquals(listOf<PushResult>(retry), first)
        registrar.endpoint("i1", "cu")
        assertTrue(second.isEmpty())
        registrar.endpoint("i2", "moi")
        assertEquals(listOf<PushResult>(token("moi")), second)
        assertEquals("k2", store.current!!.serverKey)
    }

    @Test
    fun `goi lai cung khoa giu nguyen dang ky, doi khoa thi tao moi`() {
        registrar.start("k1")
        registrar.endpoint("i1")
        registrar.start("k1")
        assertEquals("i1", syncs.last()!!.instance)
        registrar.endpoint("i1")
        registrar.start("k2")
        assertEquals("i2", syncs.last()!!.instance)
        assertFalse(receiving("i1"))
    }

    @Test
    fun `het gio lan dau thi tat han`() {
        val results = registrar.start()
        timers.single()()
        assertEquals(listOf<PushResult>(retry), results)
        assertNull(store.current)
        assertNull(syncs.last())
        registrar.endpoint("i1")
        assertTrue(changes.isEmpty())
        assertNull(store.current)
    }

    @Test
    fun `dang nhan ma dang ky lai hong thi van nhan tiep`() {
        registrar.start()
        registrar.endpoint("i1")
        val results = registrar.start()
        registrar.onFailed("i1", canRetry = true)
        assertEquals(listOf<PushResult>(retry), results)
        assertTrue(receiving("i1"))
        registrar.endpoint("i1", "b")
        assertEquals(listOf(token("b").value), changes)
    }

    @Test
    fun `hen gio cua lan cu khong pha lan moi`() {
        registrar.start("k1")
        val old = timers.single()
        val second = registrar.start("k2")
        old()
        assertTrue(second.isEmpty())
        assertTrue(receiving("i2"))
    }

    @Test
    fun `dia chi ngoai Google la loi`() {
        val results = registrar.start()
        registrar.onEndpoint("i1", "https://example.org/x", "pub", "auth")
        assertEquals(listOf<PushResult>(retry), results)
        assertNull(store.current)
    }

    @Test
    fun `thieu dich vu Google thi khong thu lai`() {
        val results = registrar.start()
        registrar.onFailed("khac", canRetry = true)
        registrar.onFailed("i1", canRetry = false)
        assertEquals(listOf<PushResult>(PushResult.Failed(canRetry = false)), results)
    }

    @Test
    fun `tat nhan xoa co truoc khi xoa thong bao roi moi huy`() {
        registrar.start()
        registrar.endpoint("i1")
        val before = syncs.size
        registrar.unregister {
            assertNull(store.current)
            assertEquals(before, syncs.size)
        }
        assertFalse(receiving("i1"))
        assertNull(syncs.last())
        registrar.start()
        assertFalse(receiving("i1"))
        assertTrue(receiving("i2"))
    }

    @Test
    fun `tat nhan khi dang dang ky`() {
        val results = registrar.start()
        registrar.unregister {}
        assertEquals(listOf<PushResult>(retry), results)
        registrar.endpoint("i1")
        assertNull(store.current)
        assertEquals(1, results.size)
    }

    @Test
    fun `tien trinh moi van nhan tin va bao ma doi`() {
        registrar.start()
        registrar.endpoint("i1")
        val reborn = create()
        reborn.endpoint("i1", "b")
        assertEquals(listOf(token("b").value), changes)
    }

    @Test
    fun `dich vu tu huy thi lan sau dang ky moi`() {
        registrar.start()
        registrar.endpoint("i1")
        registrar.onRemoved("khac")
        assertTrue(receiving("i1"))
        registrar.onRemoved("i1")
        assertNull(store.current)
        registrar.start()
        assertEquals("i2", syncs.last()!!.instance)
    }
}
