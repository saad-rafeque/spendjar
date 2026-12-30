package io.github.saadrafeque.expenses

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/** Own subclass, so the manifest entry can't clash with a plugin's FileProvider. */
class UpdateFileProvider : FileProvider()

/** Installing a downloaded release, and finding new ones while the app is closed. */
object Updates {
    const val REPO = "repo"
    private const val JOB = 7001
    private const val NOTIFICATION = 7001
    private const val CHANNEL = "updates"
    private const val DAY = 24 * 60 * 60 * 1000L

    class Refused(val code: String) : Exception(code)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("lifesync_updates", Context.MODE_PRIVATE)

    // ---- install ----

    /** Opens the system installer. Throws [Refused] when Android would reject the file anyway. */
    fun install(ctx: Context, path: String) {
        val file = File(path)
        val pm = ctx.packageManager
        val new = pm.getPackageArchiveInfo(path, signatureFlag) ?: throw Refused("invalid_apk")
        val current = pm.getPackageInfo(ctx.packageName, signatureFlag)
        if (new.packageName != ctx.packageName) throw Refused("wrong_app")
        if (PackageInfoCompat.getLongVersionCode(new) <= PackageInfoCompat.getLongVersionCode(current)) throw Refused("not_newer")
        // Some Android versions don't report the signer of an APK file; then the installer decides.
        val signers = signers(new)
        if (signers.isNotEmpty() && signers.intersect(signers(current)).isEmpty()) throw Refused("wrong_signature")

        val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".updates", file)
        ctx.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }

    @Suppress("DEPRECATION")
    private val signatureFlag =
        if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val all = if (Build.VERSION.SDK_INT >= 28) {
            info.signingInfo?.let { if (it.hasMultipleSigners()) it.apkContentsSigners else it.signingCertificateHistory }
        } else {
            info.signatures
        }
        return all?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }

    // ---- background check ----

    /** Once a day, on any network, surviving reboots. Keeps an existing schedule. */
    fun schedule(ctx: Context, repo: String) {
        val scheduler = ctx.getSystemService(JobScheduler::class.java)
        if (scheduler.allPendingJobs.any { it.id == JOB && it.extras.getString(REPO) == repo }) return
        scheduler.schedule(
            JobInfo.Builder(JOB, ComponentName(ctx, UpdateJob::class.java))
                .setPeriodic(DAY)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
                .setExtras(PersistableBundle().apply { putString(REPO, repo) })
                .build()
        )
    }

    /** The user already saw [version] in the app; don't notify about it. */
    fun markSeen(ctx: Context, version: String) {
        prefs(ctx).edit().putString("notified", version).apply()
        ctx.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION)
    }

    /** Blocking. Notifies once per release that is newer than the installed app. */
    fun check(ctx: Context, repo: String) {
        val c = URL("https://api.github.com/repos/$repo/releases/latest").openConnection() as HttpURLConnection
        val json = try {
            c.connectTimeout = 10_000
            c.readTimeout = 10_000
            c.setRequestProperty("Accept", "application/vnd.github+json")
            if (c.responseCode != 200) return
            c.inputStream.bufferedReader().use { it.readText() }
        } finally {
            c.disconnect()
        }
        val latest = JSONObject(json).optString("tag_name").removePrefix("v").removePrefix("V")
        val installed = ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: return
        if (!isNewer(latest, installed) || prefs(ctx).getString("notified", null) == latest) return
        if (notify(ctx, latest)) prefs(ctx).edit().putString("notified", latest).apply()
    }

    /** Same rules as isNewer in lib/services/updater.dart. */
    fun isNewer(a: String, b: String): Boolean {
        fun parts(v: String) = v.split('+', '-').first().split('.').map { it.toIntOrNull() ?: 0 }
        val x = parts(a)
        val y = parts(b)
        for (i in 0 until maxOf(x.size, y.size)) {
            val d = x.getOrElse(i) { 0 } - y.getOrElse(i) { 0 }
            if (d != 0) return d > 0
        }
        return false
    }

    private fun notify(ctx: Context, version: String): Boolean {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 33 &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return false
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "App updates", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "Tells you when a new version of ${ctx.getString(R.string.app_name)} is ready" }
            )
        }
        val open = PendingIntent.getActivity(
            ctx, 20, Intent(Intent.ACTION_VIEW, Uri.parse("lifesync://update"), ctx, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        nm.notify(
            NOTIFICATION,
            NotificationCompat.Builder(ctx, CHANNEL)
                .setSmallIcon(R.drawable.ic_stat_app)
                .setColor(0xFF1C7D61.toInt())
                .setContentTitle("${ctx.getString(R.string.app_name)} $version is available")
                .setContentText("Tap to update.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
        return true
    }
}

class UpdateJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        val repo = params.extras.getString(Updates.REPO) ?: return false
        thread {
            try {
                Updates.check(applicationContext, repo)
            } catch (e: Exception) {
                Log.i("Updates", "update check failed: $e") // offline; tomorrow's run tries again
            }
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters) = false
}
