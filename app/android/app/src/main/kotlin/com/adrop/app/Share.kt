package com.adrop.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException

/**
 * Sharing adrop itself (the Share page): the download link as text, or the
 * installed APK as a file through [ShareProvider]. Called on a worker
 * thread; the share sheet is started on the main one.
 */
object Share {
    /** cacheDir/share: the only folder ShareProvider serves (res/xml/share_paths.xml). */
    private const val DIR = "share"
    private const val APK_TYPE = "application/vnd.android.package-archive"

    fun link(activity: Activity, text: String) {
        start(activity, Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text))
    }

    /**
     * Copies the installed APK (applicationInfo.sourceDir) to
     * cacheDir/share/adrop-<version>.apk, once per install, and offers it
     * to other apps with a read grant on its content URI.
     */
    fun apk(activity: Activity, version: String) {
        val name = "adrop-${version.replace(Regex("[^A-Za-z0-9._+-]"), "_").ifEmpty { "app" }}.apk"
        val dir = File(activity.cacheDir, DIR)
        val copy = File(dir, name)
        val src = File(activity.applicationInfo.sourceDir)
        try {
            // A copy of the same version is reused only when it is of this
            // install: a reinstalled build of one versionName is another file.
            val fresh = copy.exists() && copy.length() == src.length() && copy.lastModified() >= src.lastModified()
            if (!fresh) {
                dir.mkdirs()
                // Older versions' copies are of no use any more.
                dir.listFiles()?.forEach { it.delete() }
                val tmp = File(dir, "$name.tmp")
                src.inputStream().use { input ->
                    tmp.outputStream().use { input.copyTo(it) }
                }
                if (!tmp.renameTo(copy)) throw IOException("rename $tmp")
            }
        } catch (e: IOException) {
            throw CodedException("share-copy", e.message ?: "$e")
        }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.share", copy)
        val send = Intent(Intent.ACTION_SEND)
            .setType(APK_TYPE)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // The grant reaches the chosen app through the chooser only with ClipData.
        send.clipData = ClipData.newRawUri(name, uri)
        start(activity, send)
    }

    private fun start(activity: Activity, send: Intent) {
        val chooser = Intent.createChooser(send, null)
        val failed = java.util.concurrent.CompletableFuture<CodedException?>()
        activity.runOnUiThread {
            try {
                activity.startActivity(chooser)
                failed.complete(null)
            } catch (e: ActivityNotFoundException) {
                failed.complete(CodedException("share-none", e.message ?: "no app to share with"))
            }
        }
        failed.get()?.let { throw it }
    }
}

/**
 * The APK copy's content URI: a FileProvider of its own, so that its
 * manifest entry does not clash with a plugin's FileProvider.
 */
class ShareProvider : FileProvider()
