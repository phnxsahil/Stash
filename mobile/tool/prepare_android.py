#!/usr/bin/env python3
"""Turn a freshly generated Flutter Android folder into the Stash build.

`flutter create --platforms=android .` writes a stock android/ directory. The
project does not commit that folder, so everything Android-specific lives here:
the app label, the internet permission, the stash:// sign-in callback, one
signing key shared by every build, and the launcher icon.

Idempotent: run it as often as you like.
"""
from __future__ import annotations

import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
TOOL = ROOT / "tool"

INTERNET = '    <uses-permission android:name="android.permission.INTERNET"/>\n'
CALLBACK = """            <!-- Spotify sign-in comes back to stash://auth-callback -->
            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="stash" android:host="auth-callback"/>
            </intent-filter>
"""

SHARE_TARGET = """            <!-- Android share sheet: send a Reel or YouTube link to Stash -->
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="text/plain"/>
            </intent-filter>
"""

SIGNING = """    // One keystore ships with the project so every build has the same
    // signature and installs over the previous one. It signs sideload builds
    // only; it is not a Play Store upload key.
    signingConfigs {
        create("stash") {
            storeFile = file("stash-debug.keystore")
            storePassword = "stashdebug"
            keyAlias = "stashdebug"
            keyPassword = "stashdebug"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("stash")
        }
    }
"""

STOCK_BUILD_TYPES = """    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
"""


MAIN_ACTIVITY = """package app.vercel.stashyourmusic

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
"""



WIDGET_RECEIVER = """        <receiver
            android:name=".StashWidgetProvider"
            android:exported="false">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/stash_widget_info"/>
        </receiver>
"""

WIDGET_PROVIDER = """package app.vercel.stashyourmusic

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

/**
 * Home screen widget: the last three tracks he stashed. The list lives in the
 * Flutter shared preferences file, so the widget reads it directly and the app
 * just asks for a refresh after every save.
 */
class StashWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = buildViews(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val KEY = "flutter.stash.history.v1"

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, StashWidgetProvider::class.java))
            if (ids.isEmpty()) return
            val views = buildViews(context)
            for (id in ids) manager.updateAppWidget(id, views)
        }

        private fun buildViews(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.stash_widget)
            val rows = intArrayOf(R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3)
            val titles = intArrayOf(R.id.widget_title_1, R.id.widget_title_2, R.id.widget_title_3)
            val artists = intArrayOf(R.id.widget_artist_1, R.id.widget_artist_2, R.id.widget_artist_3)

            val entries = readHistory(context)
            views.setViewVisibility(
                R.id.widget_empty,
                if (entries.isEmpty()) View.VISIBLE else View.GONE,
            )
            for (i in rows.indices) {
                val entry = entries.getOrNull(i)
                if (entry == null) {
                    views.setViewVisibility(rows[i], View.GONE)
                } else {
                    views.setViewVisibility(rows[i], View.VISIBLE)
                    views.setTextViewText(titles[i], entry.first)
                    views.setTextViewText(artists[i], entry.second)
                }
            }

            val open = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context,
                0,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }

        private fun readHistory(context: Context): List<Pair<String, String>> {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY, null) ?: return emptyList()
            return try {
                val array = JSONArray(raw)
                val out = ArrayList<Pair<String, String>>()
                var i = 0
                while (i < array.length() && out.size < 3) {
                    val obj = array.optJSONObject(i)
                    val title = obj?.optString("title").orEmpty()
                    if (title.isNotBlank()) {
                        out.add(title to obj?.optString("artist").orEmpty())
                    }
                    i++
                }
                out
            } catch (e: Exception) {
                emptyList()
            }
        }
    }
}
"""

WIDGET_LAYOUT = """<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/widget_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/stash_widget_bg"
    android:orientation="vertical"
    android:padding="14dp">

    <TextView
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:letterSpacing="0.12"
        android:text="@string/stash_widget_title"
        android:textColor="#53E076"
        android:textSize="10sp"
        android:textStyle="bold" />

    <TextView
        android:id="@+id/widget_empty"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:layout_marginTop="10dp"
        android:text="@string/stash_widget_empty"
        android:textColor="#8A8A8A"
        android:textSize="12sp"
        android:visibility="gone" />

    <LinearLayout
        android:id="@+id/widget_row_1"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="10dp"
        android:orientation="vertical">

        <TextView
            android:id="@+id/widget_title_1"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#F5F5F5"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_artist_1"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#9A9A9A"
            android:textSize="11sp" />
    </LinearLayout>

    <LinearLayout
        android:id="@+id/widget_row_2"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:orientation="vertical">

        <TextView
            android:id="@+id/widget_title_2"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#F5F5F5"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_artist_2"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#9A9A9A"
            android:textSize="11sp" />
    </LinearLayout>

    <LinearLayout
        android:id="@+id/widget_row_3"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="8dp"
        android:orientation="vertical">

        <TextView
            android:id="@+id/widget_title_3"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#F5F5F5"
            android:textSize="13sp"
            android:textStyle="bold" />

        <TextView
            android:id="@+id/widget_artist_3"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:ellipsize="end"
            android:maxLines="1"
            android:textColor="#9A9A9A"
            android:textSize="11sp" />
    </LinearLayout>
</LinearLayout>
"""

WIDGET_INFO = """<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/stash_widget_description"
    android:initialLayout="@layout/stash_widget"
    android:minWidth="250dp"
    android:minHeight="110dp"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen" />
"""

WIDGET_BG = """<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#131313" />
    <corners android:radius="20dp" />
    <stroke android:width="1dp" android:color="#262626" />
</shape>
"""

WIDGET_STRINGS = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="stash_widget_title">RECENTLY STASHED</string>
    <string name="stash_widget_empty">Nothing stashed yet. Share a link into Stash.</string>
    <string name="stash_widget_description">Your last three stashed tracks</string>
</resources>
"""


def write_widget() -> None:
    """Home screen widget: provider, layout, info, background and strings."""
    java = ANDROID / "app/src/main/kotlin/app/vercel/stashyourmusic/StashWidgetProvider.kt"
    java.write_text(WIDGET_PROVIDER)
    layout = ANDROID / "app/src/main/res/layout/stash_widget.xml"
    layout.parent.mkdir(parents=True, exist_ok=True)
    layout.write_text(WIDGET_LAYOUT)
    info = ANDROID / "app/src/main/res/xml/stash_widget_info.xml"
    info.parent.mkdir(parents=True, exist_ok=True)
    info.write_text(WIDGET_INFO)
    bg = ANDROID / "app/src/main/res/drawable/stash_widget_bg.xml"
    bg.parent.mkdir(parents=True, exist_ok=True)
    bg.write_text(WIDGET_BG)
    strings = ANDROID / "app/src/main/res/values/strings.xml"
    strings.parent.mkdir(parents=True, exist_ok=True)
    strings.write_text(WIDGET_STRINGS)
    print("wrote the home screen widget")


def patch_manifest_receiver() -> None:
    path = ANDROID / "app/src/main/AndroidManifest.xml"
    text = path.read_text()
    if "StashWidgetProvider" in text:
        return
    if "    </application>" in text:
        text = text.replace("    </application>", WIDGET_RECEIVER + "    </application>", 1)
    else:
        raise SystemExit("could not find the application close tag in AndroidManifest.xml")
    path.write_text(text)
    print("registered the widget in AndroidManifest.xml")



def patch_pubspec() -> None:
    """Guarantee the Cupertino icon font ships.

    flutter create owns pubspec.yaml, and a package font is only bundled when the
    app declares it, so both halves are written here: the dependency and an
    explicit font family pointing at the package asset.
    """
    path = ROOT / "pubspec.yaml"
    text = path.read_text()
    original = text

    if "cupertino_icons:" not in text:
        text = text.replace(
            "dependencies:\n  flutter:\n    sdk: flutter\n",
            "dependencies:\n  flutter:\n    sdk: flutter\n  cupertino_icons: ^1.0.8\n",
            1,
        )

    if "family: CupertinoIcons" not in text:
        anchor = "  fonts:\n"
        if anchor not in text:
            raise SystemExit("pubspec.yaml has no fonts section to extend")
        text = text.replace(
            anchor,
            anchor
            + "    - family: CupertinoIcons\n"
            + "      fonts:\n"
            + "        - asset: packages/cupertino_icons/assets/CupertinoIcons.ttf\n",
            1,
        )

    if text != original:
        path.write_text(text)
        print("patched pubspec.yaml for the icon font")


def verify_pubspec() -> None:
    text = (ROOT / "pubspec.yaml").read_text()
    missing = []
    if "cupertino_icons:" not in text:
        missing.append("cupertino_icons dependency")
    if "family: CupertinoIcons" not in text:
        missing.append("CupertinoIcons font family")
    if missing:
        raise SystemExit("pubspec.yaml is missing: " + ", ".join(missing))
    print("pubspec verified: icon font declared")


def write_main_activity() -> None:
    path = ANDROID / "app/src/main/kotlin/app/vercel/stashyourmusic/MainActivity.kt"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(MAIN_ACTIVITY)
    print("wrote MainActivity.kt")


def patch_manifest() -> None:
    path = ANDROID / "app/src/main/AndroidManifest.xml"
    text = path.read_text()
    original = text
    if "android.permission.INTERNET" not in text:
        text = text.replace(
            '<manifest xmlns:android="http://schemas.android.com/apk/res/android">',
            '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n' + INTERNET.rstrip(),
            1,
        )
    text = text.replace('android:label="stashyourmusic"', 'android:label="Stash"')
    # The share stream needs a singleTask activity.
    text = text.replace('android:launchMode="singleTop"', 'android:launchMode="singleTask"')
    # Insert both filters just before the activity closes, so this does not
    # depend on the launcher filter's exact formatting.
    if 'android:host="auth-callback"' not in text or 'android.intent.action.SEND' not in text:
        extra = ''
        if 'android:host="auth-callback"' not in text:
            extra += CALLBACK
        if 'android.intent.action.SEND' not in text:
            extra += SHARE_TARGET
        if '        </activity>' in text:
            text = text.replace('        </activity>', extra + '        </activity>', 1)
        else:
            raise SystemExit("could not find the activity close tag in AndroidManifest.xml")
    if text != original:
        path.write_text(text)
        print("patched AndroidManifest.xml")
    else:
        print("AndroidManifest.xml already patched")


def verify_manifest() -> None:
    """Fail the build instead of shipping a manifest without the share target."""
    path = ANDROID / "app/src/main/AndroidManifest.xml"
    text = path.read_text()
    missing = []
    if "android.intent.action.SEND" not in text:
        missing.append("ACTION_SEND filter")
    if 'android:launchMode="singleTask"' not in text:
        missing.append("singleTask launch mode")
    if 'android:host="auth-callback"' not in text:
        missing.append("stash:// sign-in callback")
    if "StashWidgetProvider" not in text:
        missing.append("home screen widget receiver")
    if missing:
        raise SystemExit("manifest is missing: " + ", ".join(missing))
    print("manifest verified: share target, singleTask, sign-in callback")


def patch_gradle() -> None:
    path = ANDROID / "app/build.gradle.kts"
    text = path.read_text()
    if 'create("stash")' in text:
        print("build.gradle.kts already patched")
        return
    if STOCK_BUILD_TYPES not in text:
        raise SystemExit("stock buildTypes block not found in app/build.gradle.kts")
    path.write_text(text.replace(STOCK_BUILD_TYPES, SIGNING, 1))
    print("patched app/build.gradle.kts")


def copy_assets() -> None:
    shutil.copy2(TOOL / "stash-debug.keystore", ANDROID / "app/stash-debug.keystore")
    for size, folder in ((48, "mdpi"), (72, "hdpi"), (96, "xhdpi"), (144, "xxhdpi"), (192, "xxxhdpi")):
        source = TOOL / f"ic_launcher_{size}.png"
        target = ANDROID / f"app/src/main/res/mipmap-{folder}/ic_launcher.png"
        if source.exists() and target.parent.exists():
            shutil.copy2(source, target)
    print("copied keystore and launcher icons")


def remove_stock_test() -> None:
    """`flutter create` writes a widget_test.dart that imports a template app."""
    path = ROOT / "test/widget_test.dart"
    if path.exists() and "MyApp" in path.read_text():
        path.unlink()
        print("removed stock widget_test.dart")


def main() -> int:
    if not ANDROID.exists():
        print("android/ is missing: run `flutter create --platforms=android .` first", file=sys.stderr)
        return 1
    patch_manifest()
    patch_gradle()
    patch_pubspec()
    verify_pubspec()
    copy_assets()
    write_main_activity()
    write_widget()
    patch_manifest_receiver()
    verify_manifest()
    remove_stock_test()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
