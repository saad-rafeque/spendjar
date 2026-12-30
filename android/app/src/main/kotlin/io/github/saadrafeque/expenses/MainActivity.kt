package io.github.saadrafeque.expenses

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * One channel for everything Dart can't do itself: the backup folder
 * (Storage Access Framework), home-screen widget refresh and taps, app
 * version, and installing updates.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingFolder: MethodChannel.Result? = null
    private var link: String? = null
    private val io = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        link = takeLink(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifesync/native").apply {
            setMethodCallHandler { call, result ->
                // Storage providers can be slow (or remote); never block the UI on them.
                fun inBackground(work: () -> Any?) = io.execute {
                    val done = runCatching(work)
                    runOnUiThread {
                        done.fold({ result.success(it) }, { result.error("failed", it.message, null) })
                    }
                }
                try {
                    when (call.method) {
                        "takeLink" -> result.success(link).also { link = null }
                        "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                        "openUrl" -> {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                            result.success(null)
                        }
                        "wallpaperSeed" -> result.success(
                            // The phone's Material You accent; absent before Android 12.
                            if (Build.VERSION.SDK_INT >= 31) getColor(android.R.color.system_accent1_500) else null
                        )
                        "scheduleUpdateCheck" -> {
                            Updates.schedule(this@MainActivity, call.arguments as String)
                            result.success(null)
                        }
                        "markUpdateSeen" -> {
                            Updates.markSeen(this@MainActivity, call.arguments as String)
                            result.success(null)
                        }
                        "installApk" -> {
                            Updates.install(this@MainActivity, call.arguments as String)
                            result.success(null)
                        }
                        "updateWidget" -> {
                            ExpenseWidget.save(this@MainActivity, call.arguments as String)
                            result.success(null)
                        }
                        "pickFolder" -> {
                            pendingFolder?.success(null) // a second tap replaces the first request
                            pendingFolder = null
                            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_FOLDER)
                            pendingFolder = result
                        }
                        "folderName" -> inBackground { Backups.folderName(applicationContext, call.arguments as String) }
                        "list" -> inBackground { Backups.list(applicationContext, call.arguments as String) }
                        "read" -> inBackground { Backups.read(applicationContext, call.arguments as String) }
                        "delete" -> inBackground {
                            DocumentsContract.deleteDocument(contentResolver, Uri.parse(call.arguments as String))
                            null
                        }
                        "write" -> inBackground {
                            Backups.write(applicationContext, call.argument<String>("folder")!!, call.argument<String>("name")!!, call.argument<String>("content")!!)
                            null
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Updates.Refused) {
                    result.error(e.code, null, null)
                } catch (e: Exception) {
                    result.error("failed", e.message, null)
                }
            }
        }
    }

    // singleTop: a widget tap while the app is open lands here.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeLink(intent)?.let { channel?.invokeMethod("link", it) }
    }

    /**
     * The link a widget or notification opened us with, once. Android hands the
     * same intent back when the app is reopened from Recents or recreated, and
     * that must not open "Add expense" again.
     */
    private fun takeLink(intent: Intent?): String? {
        val link = intent?.data?.toString()
        intent?.data = null
        val fromRecents = (intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return if (fromRecents) null else link
    }

    override fun onDestroy() {
        io.shutdown() // finishes a backup that is being written
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_FOLDER) return
        val uri = data?.data
        if (resultCode == Activity.RESULT_OK && uri != null) {
            try {
                contentResolver.takePersistableUriPermission(
                    uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
                pendingFolder?.success(uri.toString())
            } catch (e: SecurityException) {
                pendingFolder?.error("failed", e.message, null)
            }
        } else {
            pendingFolder?.success(null)
        }
        pendingFolder = null
    }

    companion object {
        private const val PICK_FOLDER = 4201
    }
}
