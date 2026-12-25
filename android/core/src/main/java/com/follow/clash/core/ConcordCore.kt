package com.follow.clash.core

import android.util.Log
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.URI

/** Parallel Concord service facade; the legacy Mihomo Core remains the active runtime. */
object ConcordCore {
    private val client by lazy {
        CoreClient(NativeCore, clientName = "qndxx-android-service", clientVersion = "6.6.7") { message ->
            Log.w(TAG, message)
        }
    }

    private val tunLock = Any()

    fun startEngine(): Result<Unit> = runCatching {
        val state = client.snapshot("engine.state", emptyMap())
        val running = state?.getAsJsonObject("snapshot")?.get("state")?.asString == "running"
        if (!running) client.call("engine.start")
    }

    fun stopEngine() {
        try {
            val state = client.snapshot("engine.state", emptyMap())
            if (state?.getAsJsonObject("snapshot")?.get("state")?.asString == "running") {
                client.call("engine.stop")
            }
        } catch (error: CoreCallException) {
            Log.w(TAG, "engine.stop failed: ${error.message}")
        }
    }

    fun startTun(
        fd: Int,
        protect: (Int) -> Boolean,
        resolveUid: (protocol: Int, source: InetSocketAddress, target: InetSocketAddress) -> Int,
        resolvePackage: (uid: Int) -> String,
        mtu: Int,
        address: List<String>,
        dns: List<String>,
        congestionController: String?,
    ) = synchronized(tunLock) {
        NativeCore.setPlatformHost(Host(protect, resolveUid, resolvePackage))
        try {
            // Concord owns fd after adoption. A zero handle means it rejected and closed it.
            val handle = NativeCore.adoptFd(fd)
            check(handle != 0L) { "the Concord core is not running" }
            val params = buildMap<String, Any?> {
                put("source", mapOf("kind" to "inherited", "handle" to handle))
                put("mtu", mtu)
                put("address", address)
                put("dns", dns)
                congestionController?.takeIf { it.isNotEmpty() }?.let {
                    put("congestionController", it)
                }
            }
            client.call("tun.start", params)
        } catch (error: Exception) {
            NativeCore.setPlatformHost(null)
            throw error
        }
    }

    fun stopTun() = synchronized(tunLock) {
        try {
            client.call("tun.stop")
        } catch (error: CoreCallException) {
            Log.w(TAG, "tun.stop failed: ${error.message}")
        } finally {
            NativeCore.setPlatformHost(null)
        }
    }

    private class Host(
        private val protectFd: (Int) -> Boolean,
        private val uidFor: (Int, InetSocketAddress, InetSocketAddress) -> Int,
        private val packageFor: (Int) -> String,
    ) : PlatformHost {
        override fun protect(fd: Int): Boolean =
            runCatching { protectFd.invoke(fd) }.getOrDefault(false)

        override fun resolveUid(protocol: Int, source: String, target: String): Int =
            runCatching { uidFor.invoke(protocol, socketAddress(source), socketAddress(target)) }
                .getOrDefault(-1)

        override fun resolvePackage(uid: Int): String =
            runCatching { packageFor.invoke(uid) }.getOrDefault("")
    }

    private fun socketAddress(address: String): InetSocketAddress {
        val uri = URI("tcp://$address")
        val host = requireNotNull(uri.host) { "Missing host in address: $address" }
        require(uri.port >= 0) { "Missing port in address: $address" }
        return InetSocketAddress(InetAddress.getByName(host), uri.port)
    }

    private const val TAG = "QNDXX-Concord"
}
