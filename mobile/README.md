# Stash for Android (Flutter)

The native app: its own screens, its own branding, no webview and no website in
a shell. Same backend as the web app (`stash-jxhc.onrender.com`).

## Run it

```bash
cd mobile
flutter create --platforms=android --org app.vercel --project-name stashyourmusic .
python3 tool/prepare_android.py   # app label, internet, stash:// callback, signing key, icon
flutter pub get
flutter run
```

`android/` is generated, not committed, so the `flutter create` above is the
first step after a fresh clone. `tool/prepare_android.py` applies everything
Android-specific in one pass and is safe to re-run.

## Build the APK

```bash
flutter build apk --release
# build/app/outputs/flutter-apk/app-release.apk
```

CI does the same on every push that touches `mobile/` and publishes the APK as
the `android-native-v1` release. The keystore in `tool/` is a sideload key: every
build shares it, so a new APK installs over the old one.

## What works

- Capture: paste an Instagram Reel or YouTube link, the backend recognises the
  track, and with Spotify connected it saves straight to Liked Songs.
- Library: every stash kept on the phone, grouped by day, searchable, filterable
  by source, with open-in-Spotify, copy link and remove.
- Stats: capture volume, weekday chart, discovery insight, source split, top
  genres.
- Settings: Spotify connect, auto-add, theme, clear history.

## Spotify sign-in

Sign-in goes through the same Supabase project the website uses, with the
Spotify provider. It returns to `stash://auth-callback`, so that URL has to be
in the Supabase project's redirect allow list:

Supabase dashboard, Authentication, URL Configuration, Redirect URLs: add
`stash://auth-callback`.

Without that entry Spotify sign-in lands on a blank page and no session comes
back. Recognition and the library work either way.
