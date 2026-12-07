package com.adrop.app

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import com.adrop.core.Core as GoCore
import java.io.File
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/** A failure the UI tells apart by its code (MethodChannel error code). */
class CodedException(val code: String, message: String) : Exception(message)

/**
 * Updates of the app, only when the user taps: the core compares this build
 * with latest.json of the latest release and downloads the APK with a
 * verified SHA-256 (internal/update); this installs it through a
 * PackageInstaller session. Android itself refuses an APK that is not signed
 * with the installed app's key.
 */
object Updater {
    private const val TAG = "adrop"

    /** The core's update.Result as JSON: current, latest, newer, installable, page. */
    fun check(): String = GoCore.updateCheck()

    // The system's answer to the running install session (InstallReceiver):
    // null when the install went on, otherwise why not.
    @Volatile
    private var result: CompletableFuture<CodedException?>? = null

    // The window in front: the system's confirmation is started from it.
    @Volatile
    var front: Activity? = null

    // One install at a time: the Settings row forgets that it is busy when the
    // page is left, and a second install would share the download and result.
    private val installing = java.util.concurrent.atomic.AtomicBoolean(false)

    /**
     * Downloads the newer APK and hands it to the system installer, then
     * waits for the system's answer. Returns when the install went on (the
     * system then replaces the app); throws when it was refused or cancelled.
     * Runs on a worker thread: the download and the wait block.
     */
    fun install(activity: Activity) {
        if (!installing.compareAndSet(false, true)) {
            throw CodedException("update-busy", "an update is already being installed")
        }
        try {
            installOnce(activity)
        } finally {
            installing.set(false)
        }
    }

    private fun installOnce(activity: Activity) {
        if (!activity.packageManager.canRequestPackageInstalls()) {
            activity.runOnUiThread {
                activity.startActivity(
                    Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")),
                )
            }
            throw CodedException("install-permission", "allow adrop to install apps, then try again")
        }
        val dir = File(activity.cacheDir, "update").apply { mkdirs() }
        val apk = File(GoCore.updateDownload(dir.path))
        try {
            val answer = CompletableFuture<CodedException?>()
            result = answer
            commit(activity, apk)
            val why = try {
                answer.get(10, TimeUnit.MINUTES)
            } catch (e: TimeoutException) {
                throw CodedException("update-failed", "the system did not answer the install")
            }
            if (why != null) throw why
        } finally {
            result = null
            apk.delete()
        }
    }

    private fun commit(ctx: Context, apk: File) {
        val installer = ctx.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(ctx.packageName)
        // No question when the system allows it (the app updates itself,
        // Android 12+); otherwise the system asks as usual.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { s ->
                s.openWrite("adrop.apk", 0, apk.length()).use { out ->
                    apk.inputStream().use { it.copyTo(out) }
                    s.fsync(out)
                }
                val done = PendingIntent.getBroadcast(
                    ctx, id, Intent(ctx, InstallReceiver::class.java).setPackage(ctx.packageName),
                    // Mutable: the system fills in the status.
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0),
                )
                s.commit(done.intentSender)
            }
        } catch (e: Exception) {
            runCatching { installer.abandonSession(id) }
            throw e
        }
    }

    /** InstallReceiver reports what the system answered to the session. */
    internal fun answer(ctx: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val text = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""
        Log.i(TAG, "update: install status $status $text")
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                val a = front
                if (a != null) {
                    a.startActivity(ask)
                } else {
                    result?.complete(CodedException("update-failed", "the system asks to confirm with no adrop window in front"))
                }
            }
            PackageInstaller.STATUS_SUCCESS -> result?.complete(null)
            PackageInstaller.STATUS_FAILURE_ABORTED ->
                result?.complete(CodedException("update-cancelled", "the install was cancelled"))
            else -> result?.complete(CodedException("update-failed", "the install failed: ${text.ifEmpty { "status $status" }}"))
        }
    }
}

/** Receives the install session's status (Updater.commit). */
class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) = Updater.answer(ctx, intent)
}
