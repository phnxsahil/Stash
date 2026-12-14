package app.vercel.stashyourmusic

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Holds a link shared into Stash from the Android share sheet and hands it to
 * the Flutter side when it asks. The manifest already declares the
 * ACTION_SEND text/plain filter and singleTask launch mode.
 */
class MainActivity : FlutterActivity() {
    private var sharedText: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "stash/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedText" -> {
                        result.success(sharedText)
                        sharedText = null
                    }
                    else -> result.notImplemented()
                }
            }
        // The home screen widget reads the same history the app writes, so the
        // app only has to say "the list changed".
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "stash/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "refreshWidget" -> {
                        StashWidgetProvider.refresh(this)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureSharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureSharedText(intent)
    }

    private fun captureSharedText(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!text.isNullOrBlank()) {
                sharedText = text
            }
        }
    }
}
