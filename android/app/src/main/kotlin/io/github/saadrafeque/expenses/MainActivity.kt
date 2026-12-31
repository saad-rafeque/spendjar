package io.github.saadrafeque.expenses

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.provider.DocumentsContract
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * One channel for everything Dart can't do itself: the backup folder
 * (Storage Access Framework), home-screen widget refresh and taps, app
 * version, app lock, and installing updates.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingFolder: MethodChannel.Result? = null
    private var pendingUnlock: MethodChannel.Result? = null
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
                        "openEmail" -> {
                            startActivity(Intent(Intent.ACTION_SENDTO, Uri.parse(call.arguments as String)))
                            result.success(null)
                        }
                        "openWhatsApp" -> result.success(openWhatsApp(call.arguments as String))
                        "wallpaperSeed" -> result.success(
                            // The phone's Material You accent; absent before Android 12.
                            if (Build.VERSION.SDK_INT >= 31) getColor(android.R.color.system_accent1_500) else null
                        )
                        "canLock" -> result.success(keyguard.isDeviceSecure)
                        "unlock" -> unlock(call.arguments as String, result)
                        "hideInRecents" -> {
                            val hide = call.arguments as Boolean
                            if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!hide)
                            // Older phones only have the flag that also blocks screenshots.
                            else if (hide) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                            result.success(null)
                        }
                        "setFrameRate" -> {
                            val hz = call.arguments as Double
                            window.attributes = window.attributes.apply { preferredRefreshRate = hz.toFloat() }
                            result.success(null)
                        }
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
                            // Draws pictures: not on the thread that draws the app.
                            val json = call.arguments as String
                            inBackground { ExpenseWidget.save(applicationContext, json); null }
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

    /** WhatsApp, or WhatsApp Business; either one asks which chat [text] is for. */
    private fun openWhatsApp(text: String): Boolean = listOf("com.whatsapp", "com.whatsapp.w4b").any { app ->
        try {
            startActivity(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text).setPackage(app))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private val keyguard get() = getSystemService(KeyguardManager::class.java)

    /** Answers true when the owner proved who they are, or the phone has no lock at all. */
    @Suppress("DEPRECATION") // the only way before Android 11
    private fun unlock(title: String, result: MethodChannel.Result) {
        if (!keyguard.isDeviceSecure) return result.success(true)
        finishUnlock(false) // a second request replaces the first
        if (Build.VERSION.SDK_INT >= 30) {
            pendingUnlock = result
            BiometricPrompt.Builder(this)
                .setTitle(title)
                .setAllowedAuthenticators(Authenticators.BIOMETRIC_WEAK or Authenticators.DEVICE_CREDENTIAL)
                .build()
                .authenticate(CancellationSignal(), mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult?) = finishUnlock(true, result)
                    override fun onAuthenticationError(code: Int, message: CharSequence?) = finishUnlock(false, result)
                })
        } else {
            startActivityForResult(keyguard.createConfirmDeviceCredentialIntent(title, null), UNLOCK)
            pendingUnlock = result
        }
    }

    /** Answers the open request once; a late answer to an older one is dropped. */
    private fun finishUnlock(ok: Boolean, of: MethodChannel.Result? = pendingUnlock) {
        if (of == null || of !== pendingUnlock) return
        pendingUnlock = null
        of.success(ok)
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
        if (requestCode == UNLOCK) finishUnlock(resultCode == Activity.RESULT_OK)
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
        private const val UNLOCK = 4202
    }
}
