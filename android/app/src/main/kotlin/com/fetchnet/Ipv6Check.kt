package com.fetchnet

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.os.SystemClock
import android.util.Log
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.InetSocketAddress
import java.util.concurrent.ExecutorService
import java.util.concurrent.Future
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit

/**
 * Whether IPv6 works on the current network, so that yt-dlp can be kept to
 * IPv4 when it doesn't.
 *
 * Some networks (and some phones' Wi-Fi, such as beta OS builds) hand out a
 * global IPv6 address and route, yet no IPv6 packet ever gets an answer.
 * Browsers and Dart's HttpClient quietly fall back to IPv4. yt-dlp's Python
 * tries every IPv6 address in turn with a 20-second timeout per request, so
 * a lookup sits on "Reading link" for ever.
 *
 * The check runs once per network (in the background as soon as the network
 * changes) and is redone after [TTL_MS].
 */
class Ipv6Check(context: Context, private val executor: ExecutorService) {

    private companion object {
        const val TAG = "FetchNet"
        const val PROBE_HOST = "www.youtube.com"
        const val PROBE_PORT = 443
        const val CONNECT_TIMEOUT_MS = 2500
        /** IPv6 addresses tried before IPv6 is called broken. */
        const val ADDRESSES_TRIED = 2
        /** Longest a yt-dlp run waits for a check that's still running. */
        const val WAIT_MS = 8000L
        const val TTL_MS = 10L * 60 * 1000
    }

    /** A check, for one network with one set of IPv6 addresses. */
    private data class Entry(
        val network: Long,
        val addresses: String,
        val startedAt: Long,
        val result: Future<Boolean>,
    )

    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private var entry: Entry? = null
    private var watching = false

    // Each only starts a check when the network or its IPv6 addresses changed
    // (they're called straight away on registering, for the current network).
    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            current(network)
        }

        override fun onLinkPropertiesChanged(network: Network, linkProperties: LinkProperties) {
            current(network)
        }

        override fun onLost(network: Network) = forget(network)
    }

    /** Checks the current network now and again whenever it changes. */
    @Synchronized
    fun watch() {
        if (watching) return
        try {
            connectivity?.registerDefaultNetworkCallback(callback)
            watching = true
        } catch (e: Exception) {
            Log.w(TAG, "Couldn't watch network changes", e)
        }
        current()
    }

    @Synchronized
    fun stop() {
        if (!watching) return
        runCatching { connectivity?.unregisterNetworkCallback(callback) }
        watching = false
    }

    /**
     * True when yt-dlp should be told `--force-ipv4` on the current network.
     * Waits for a check still running, for a few seconds at most; when in
     * doubt, it answers false and leaves yt-dlp as it is.
     */
    fun forceIpv4(): Boolean = try {
        current()?.get(WAIT_MS, TimeUnit.MILLISECONDS) ?: false
    } catch (e: Exception) {
        false
    }

    @Synchronized
    private fun forget(network: Network) {
        if (entry?.network == network.networkHandle) entry = null
    }

    /** The check for [network] (the default one): cached, or started now. */
    @Synchronized
    private fun current(network: Network? = connectivity?.activeNetwork): Future<Boolean>? {
        if (network == null) return null
        val handle = network.networkHandle
        val addresses = globalIpv6(connectivity?.getLinkProperties(network))
        val now = SystemClock.elapsedRealtime()
        entry?.let {
            if (it.network == handle && it.addresses == addresses && now - it.startedAt < TTL_MS) return it.result
        }
        val task = FutureTask { probe(network) }
        entry = Entry(handle, addresses, now, task)
        executor.execute(task)
        return task
    }

    /** The network's global IPv6 addresses, as one string to compare. */
    private fun globalIpv6(link: LinkProperties?): String =
        link?.linkAddresses.orEmpty()
            .map { it.address }
            .filter(::isGlobalIpv6)
            .mapNotNull { it.hostAddress }
            .sorted()
            .joinToString(",")

    /**
     * True when the network has a global IPv6 address, YouTube can't be
     * reached over IPv6, and it can be reached over IPv4. Anything else
     * (IPv6 working, no IPv6 at all, or the whole network down) is false:
     * forcing IPv4 would change nothing there, or break an IPv6-only network.
     */
    private fun probe(network: Network): Boolean {
        try {
            // Without a global IPv6 address, yt-dlp never tries IPv6 anyway.
            if (globalIpv6(connectivity?.getLinkProperties(network)).isEmpty()) return false
            val addresses = network.getAllByName(PROBE_HOST).toList()
            val v6 = addresses.filterIsInstance<Inet6Address>()
            if (v6.isEmpty()) return false
            if (v6.take(ADDRESSES_TRIED).any { canConnect(network, it) }) return false
            val v4 = addresses.filterIsInstance<Inet4Address>().firstOrNull() ?: return false
            val ipv4Works = canConnect(network, v4)
            if (ipv4Works) Log.i(TAG, "IPv6 doesn't work on this network: yt-dlp will use IPv4")
            return ipv4Works
        } catch (e: Exception) {
            Log.w(TAG, "IPv6 check failed", e)
            return false
        }
    }

    private fun isGlobalIpv6(address: InetAddress): Boolean {
        if (address !is Inet6Address) return false
        if (address.isLinkLocalAddress || address.isLoopbackAddress || address.isSiteLocalAddress) return false
        // Unique local addresses (fc00::/7) don't reach the internet either.
        return (address.address[0].toInt() and 0xFE) != 0xFC
    }

    private fun canConnect(network: Network, address: InetAddress): Boolean = try {
        network.socketFactory.createSocket().use { socket ->
            socket.connect(InetSocketAddress(address, PROBE_PORT), CONNECT_TIMEOUT_MS)
            true
        }
    } catch (e: Exception) {
        false
    }
}
