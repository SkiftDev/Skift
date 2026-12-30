package com.skift.app.dsp

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.IBinder
import android.os.ParcelFileDescriptor
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.concurrent.TimeUnit

/**
 * Active external playback session discovered directly from Android's
 * `media.audio_flinger` service dump.
 *
 * Works on BOTH non-rooted devices (with one-time `android.permission.DUMP`
 * granted via ADB, identical to Skift Sound Lab) and rooted devices.
 */
object AudioFlingerSessionScanner {

    data class DiscoveredSession(
        val sessionId: Int,
        val packageName: String,
        val uid: Int,
        val isActive: Boolean,
    )

    private data class SessionOwner(
        val pid: Int,
        val uid: Int,
        val name: String,
    )

    // Matches Global session refs rows:
    //   34729    1   22648  10320  app.morphe.android.apps.youtube.music
    private val GLOBAL_REF_REGEX = Regex(
        """^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s*$""",
    )

    // Matches Notification Clients rows:
    //   22648  10320  app.morphe.android.apps.youtube.music
    private val NOTIF_CLIENT_REGEX = Regex(
        """^\s*(\d+)\s+(\d+)\s+(\S+)\s*$""",
    )

    // Matches AudioFlinger Track rows (Android 10..15):
    //   [optional Type e.g. F1]  Id  Active(yes|no)  Client(pid)  Session(id)  PortId  State(A/I/S/P) ...
    private val TRACK_ROW_REGEX = Regex(
        """^\s*(?:[A-Za-z0-9_]+\s+)?(\d+)\s+(yes|no)\s+(\d+)\s+(\d+)\s+(\d+)\s+([A-Za-z])\b(.*)$""",
    )

    fun hasDumpPermission(context: Context): Boolean {
        return context.checkSelfPermission(Manifest.permission.DUMP) ==
            PackageManager.PERMISSION_GRANTED
    }

    /**
     * Scans `media.audio_flinger` for live external playback sessions.
     * Returns `null` if dumping is unavailable (e.g. `DUMP` permission not granted),
     * or a list of discovered sessions (possibly empty if nothing is playing).
     */
    fun scanActiveSessions(context: Context): List<DiscoveredSession>? {
        if (!hasDumpPermission(context)) return null
        val dumpText = dumpAudioFlingerViaBinder() ?: dumpAudioFlingerViaExec() ?: return null
        return parseAudioFlingerDump(
            dumpText = dumpText,
            ownPackageName = context.packageName,
            uidToPackageResolver = { uid ->
                try {
                    context.packageManager.getPackagesForUid(uid)?.firstOrNull()
                } catch (_: Throwable) {
                    null
                }
            },
        )
    }

    /**
     * Pure parser for `dumpsys media.audio_flinger` output (unit-testable on JVM).
     */
    fun parseAudioFlingerDump(
        dumpText: String,
        ownPackageName: String?,
        uidToPackageResolver: (Int) -> String? = { null },
    ): List<DiscoveredSession> {
        val sessionOwners = HashMap<Int, SessionOwner>()
        val pidOwners = HashMap<Int, SessionOwner>()

        var section = ""
        val lines = dumpText.lineSequence().toList()

        // Pass 1: collect session -> (pid, uid, name) and pid -> (uid, name)
        for (line in lines) {
            val trimmed = line.trim()
            when {
                trimmed.startsWith("Global session refs:") -> {
                    section = "global_refs"
                    continue
                }
                trimmed.startsWith("Notification Clients:") -> {
                    section = "notif_clients"
                    continue
                }
                trimmed.startsWith("Hardware status:") ||
                    trimmed.startsWith("Output thread") ||
                    trimmed.startsWith("Input thread") ||
                    trimmed.startsWith("Standby") ||
                    trimmed.isEmpty() -> {
                    if (section == "global_refs" || section == "notif_clients") {
                        section = ""
                    }
                }
            }

            if (section == "global_refs") {
                val m = GLOBAL_REF_REGEX.matchEntire(line) ?: continue
                val sid = m.groupValues[1].toIntOrNull() ?: continue
                val pid = m.groupValues[3].toIntOrNull() ?: continue
                val uid = m.groupValues[4].toIntOrNull() ?: continue
                val name = m.groupValues[5]
                if (uid >= 10000 && !isSystemNoiseName(name)) {
                    val owner = SessionOwner(pid, uid, name)
                    sessionOwners.putIfAbsent(sid, owner)
                    pidOwners.putIfAbsent(pid, owner)
                }
            } else if (section == "notif_clients") {
                val m = NOTIF_CLIENT_REGEX.matchEntire(line) ?: continue
                val pid = m.groupValues[1].toIntOrNull() ?: continue
                val uid = m.groupValues[2].toIntOrNull() ?: continue
                val name = m.groupValues[3]
                if (uid >= 10000 && !isSystemNoiseName(name)) {
                    pidOwners.putIfAbsent(pid, SessionOwner(pid, uid, name))
                }
            }
        }

        // Pass 2: parse Track tables for active playback tracks
        val discoveredBySession = LinkedHashMap<Int, DiscoveredSession>()
        var inTracksTable = false

        for (line in lines) {
            val trimmed = line.trim()
            if (trimmed.contains("Tracks of which")) {
                inTracksTable = true
                continue
            }
            if (inTracksTable) {
                if (trimmed.startsWith("Type") && trimmed.contains("Active") && trimmed.contains("Session")) {
                    continue
                }
                if (trimmed.contains("Effect Chains") ||
                    trimmed.startsWith("Local log:") ||
                    trimmed.startsWith("Output thread") ||
                    trimmed.startsWith("Input thread")
                ) {
                    inTracksTable = false
                    continue
                }
                val m = TRACK_ROW_REGEX.matchEntire(line) ?: continue
                val activeStr = m.groupValues[2]
                val clientPid = m.groupValues[3].toIntOrNull() ?: continue
                val sessionId = m.groupValues[4].toIntOrNull() ?: continue
                val stateChar = m.groupValues[6]
                if (sessionId <= 0) continue

                val isActive = (activeStr == "yes") || (stateChar == "A")
                val owner = sessionOwners[sessionId] ?: pidOwners[clientPid] ?: continue
                val resolvedPkg = resolvePackageName(owner, uidToPackageResolver) ?: continue
                if (!ownPackageName.isNullOrEmpty() && resolvedPkg == ownPackageName) continue

                val prev = discoveredBySession[sessionId]
                if (prev == null || (isActive && !prev.isActive)) {
                    discoveredBySession[sessionId] = DiscoveredSession(
                        sessionId = sessionId,
                        packageName = resolvedPkg,
                        uid = owner.uid,
                        isActive = isActive,
                    )
                }
            }
        }

        return discoveredBySession.values.toList()
    }

    private fun resolvePackageName(
        owner: SessionOwner,
        uidToPackageResolver: (Int) -> String?,
    ): String? {
        val raw = owner.name.trim()
        if (raw.contains('.') && !isSystemNoiseName(raw)) {
            return raw.substringBefore(':')
        }
        val fromPm = uidToPackageResolver(owner.uid)?.trim()
        if (!fromPm.isNullOrEmpty() && !isSystemNoiseName(fromPm)) {
            return fromPm
        }
        return null
    }

    private fun isSystemNoiseName(name: String): Boolean {
        val low = name.lowercase()
        return low == "media" ||
            low == "audioserver" ||
            low.startsWith("android.uid.") ||
            low == "com.android.systemui" ||
            low == "com.android.phone"
    }

    private fun dumpAudioFlingerViaBinder(): String? {
        var readFd: ParcelFileDescriptor? = null
        var writeFd: ParcelFileDescriptor? = null
        return try {
            val smClass = Class.forName("android.os.ServiceManager")
            val getService = smClass.getDeclaredMethod("getService", String::class.java).apply {
                isAccessible = true
            }
            val binder = getService.invoke(null, "media.audio_flinger") as? IBinder ?: return null
            val pipe = ParcelFileDescriptor.createPipe()
            readFd = pipe[0]
            writeFd = pipe[1]

            val sb = StringBuilder(32768)
            val readerThread = Thread {
                try {
                    BufferedReader(
                        InputStreamReader(ParcelFileDescriptor.AutoCloseInputStream(readFd)),
                    ).use { br ->
                        var line: String?
                        while (br.readLine().also { line = it } != null) {
                            sb.append(line).append('\n')
                        }
                    }
                } catch (_: Throwable) {
                }
            }
            readerThread.start()
            try {
                binder.dump(writeFd.fileDescriptor, emptyArray())
            } finally {
                try {
                    writeFd.close()
                } catch (_: Throwable) {
                }
                writeFd = null
            }
            readerThread.join(1500L)
            readFd = null
            sb.toString().takeIf { it.isNotEmpty() }
        } catch (_: Throwable) {
            null
        } finally {
            try {
                writeFd?.close()
            } catch (_: Throwable) {
            }
            try {
                readFd?.close()
            } catch (_: Throwable) {
            }
        }
    }

    private fun dumpAudioFlingerViaExec(): String? {
        var proc: Process? = null
        return try {
            proc = Runtime.getRuntime().exec(arrayOf("dumpsys", "media.audio_flinger"))
            val output = proc.inputStream.bufferedReader().use { it.readText() }
            proc.waitFor(1500L, TimeUnit.MILLISECONDS)
            output.takeIf { it.isNotEmpty() }
        } catch (_: Throwable) {
            null
        } finally {
            try {
                proc?.destroy()
            } catch (_: Throwable) {
            }
        }
    }
}
