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
    verify_manifest()
    copy_assets()
    write_main_activity()
    remove_stock_test()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
