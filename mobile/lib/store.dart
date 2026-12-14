import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'api.dart';
import 'models.dart';

/// Public Supabase project the web app already uses. The anon key is the same
/// public key that ships in the website bundle; it is not a secret.
const String kSupabaseUrl = 'https://kxjbjoyufrqcqcujqwml.supabase.co';
const String kSupabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imt4amJqb3l1ZnJxY3FjdWpxd21sIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjY2OTIyODQsImV4cCI6MjA4MjI2ODI4NH0.pYyAZYFQHb0udnd_foKZMeSJi3f3UNEpi6lSQEtWHJM';

/// Where Spotify sends the browser back to. Must be listed in the Supabase
/// project's redirect allow list before the round trip can complete.
const String kAuthRedirect = 'stash://auth-callback';

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({StashApi? api}) : api = api ?? StashApi();

  final StashApi api;

  List<StashEntry> history = const [];
  SpotifyAccount? spotify;
  ThemeMode themeMode = ThemeMode.system;
  bool autoAdd = true;
  bool ready = false;
  bool seenWelcome = false;
  bool connecting = false;
  String? connectionError;

  /// Stops the connect button from spinning forever when the sign-in never
  /// comes back (for example when the redirect URL is not registered).
  Timer? _connectWatchdog;

  /// A link handed over by the Android share sheet, waiting for the Capture screen.
  String? pendingSharedLink;
  static const MethodChannel _shareChannel = MethodChannel('stash/share');
  static const MethodChannel _widgetChannel = MethodChannel('stash/widget');

  SharedPreferences? _prefs;
  StreamSubscription<AuthState>? _authSub;
  bool _supabaseReady = false;

  static const _kHistory = 'stash.history.v1';
  static const _kSpotify = 'stash.spotify.v1';
  static const _kTheme = 'stash.theme.v1';
  static const _kAutoAdd = 'stash.autoadd.v1';
  static const _kWelcome = 'stash.welcome.v1';

  bool get connected => spotify != null;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_kHistory);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        history = list
            .whereType<Map<String, dynamic>>()
            .map(StashEntry.fromJson)
            .toList(growable: false);
      } catch (_) {
        history = const [];
      }
    }
    final rawSpotify = _prefs!.getString(_kSpotify);
    if (rawSpotify != null && rawSpotify.isNotEmpty) {
      try {
        spotify = SpotifyAccount.fromJson(jsonDecode(rawSpotify) as Map<String, dynamic>);
      } catch (_) {
        spotify = null;
      }
    }
    themeMode = switch (_prefs!.getString(_kTheme)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    autoAdd = _prefs!.getBool(_kAutoAdd) ?? true;
    seenWelcome = _prefs!.getBool(_kWelcome) ?? false;
    ready = true;
    notifyListeners();
    await _startAuth();
    await _startShareIntake();
  }

  /// Android share sheet: a Reel or YouTube link shared into Stash.
  /// The activity holds the text and hands it over through a channel; the app
  /// asks on launch and again whenever it comes back to the foreground.
  Future<void> _startShareIntake() async {
    WidgetsBinding.instance.addObserver(this);
    await _pollSharedText();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pollSharedText();
  }

  Future<void> _pollSharedText() async {
    try {
      final text = await _shareChannel.invokeMethod<String>('getInitialSharedText');
      if (text != null && text.trim().isNotEmpty) _takeShared(text);
    } catch (_) {
      // Sharing is a convenience; the app works without it.
    }
  }

  void _takeShared(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(r'https?://\S+').firstMatch(trimmed);
    final link = match?.group(0) ?? trimmed;
    final lower = link.toLowerCase();
    if (lower.contains('instagram.com') || lower.contains('youtube.com') || lower.contains('youtu.be')) {
      pendingSharedLink = link;
      notifyListeners();
    }
  }

  /// Hands the waiting shared link to the caller once.
  String? takePendingSharedLink() {
    final link = pendingSharedLink;
    pendingSharedLink = null;
    return link;
  }

  Future<void> _startAuth() async {
    if (_supabaseReady) return;
    try {
      await Supabase.initialize(
        url: kSupabaseUrl,
        publishableKey: kSupabaseAnonKey,
      );
      _supabaseReady = true;
    } catch (_) {
      return;
    }
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(_onAuthState);
    final current = Supabase.instance.client.auth.currentSession;
    if (current != null) _applySession(current);
  }

  void _onAuthState(AuthState state) {
    final session = state.session;
    if (session == null) {
      if (state.event == AuthChangeEvent.signedOut) {
        spotify = null;
        _persistSpotify();
      }
      return;
    }
    _applySession(session);
  }

  void _applySession(Session session) {
    final providerToken = session.providerToken;
    if (providerToken == null || providerToken.isEmpty) return;
    final int seconds = session.expiresIn is int ? session.expiresIn as int : 3600;
    final meta = session.user.userMetadata;
    final name = (meta?['preferred_username'] ?? meta?['name'] ?? meta?['email']) as String?;
    spotify = SpotifyAccount(
      accessToken: providerToken,
      refreshToken: session.providerRefreshToken,
      userName: name,
      expiresAt: DateTime.now().add(Duration(seconds: seconds)),
    );
    connectionError = null;
    connecting = false;
    _connectWatchdog?.cancel();
    _persistSpotify();
  }

  /// Opens the Spotify sign-in page through Supabase's Spotify provider, the
  /// same one the website uses, and comes back to stash://auth-callback.
  Future<void> connectSpotify() async {
    if (!_supabaseReady) {
      await _startAuth();
    }
    if (!_supabaseReady) {
      connectionError = 'Sign-in is not available right now.';
      notifyListeners();
      return;
    }
    connecting = true;
    connectionError = null;
    notifyListeners();
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.spotify,
        redirectTo: kAuthRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
        scopes: 'user-library-modify user-library-read playlist-modify-private playlist-read-private user-read-private',
      );
    } catch (error) {
      connectionError = 'Spotify sign-in could not start: $error';
      connecting = false;
      notifyListeners();
      return;
    }
    // The browser is open now. Wait for the link back, but never forever: when
    // stash://auth-callback is not registered in Supabase nothing comes back,
    // and the button would sit on "Opening Spotify..." for good.
    _connectWatchdog?.cancel();
    _connectWatchdog = Timer(const Duration(seconds: 60), () {
      if (!connecting || spotify != null) return;
      connecting = false;
      connectionError = 'Spotify never sent you back to Stash. In Supabase, open '
          'Authentication then URL Configuration and add stash://auth-callback '
          'to the redirect URLs. Then tap Connect Spotify again.';
      notifyListeners();
    });
  }

  Future<void> disconnectSpotify() async {
    try {
      if (_supabaseReady) {
        await Supabase.instance.client.auth.signOut();
      }
    } catch (_) {}
    spotify = null;
    _persistSpotify();
  }

  /// Refreshes the Spotify access token when it is close to expiring, so a save
  /// does not fail an hour after connecting.
  Future<String?> _validToken() async {
    final account = spotify;
    if (account == null) return null;
    if (!account.expired) return account.accessToken;
    final refreshToken = account.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) return account.accessToken;
    try {
      final refreshed = await api.refresh(refreshToken);
      spotify = refreshed.copyWith(userName: account.userName);
      _persistSpotify();
      return refreshed.accessToken;
    } catch (_) {
      return account.accessToken;
    }
  }

  Future<RecognizedTrack> recognize(String url) => api.recognize(url);

  /// Saves a recognised track. Returns the playlist name Spotify reported.
  Future<SaveRecord> saveTrack(RecognizedTrack track, {String source = 'Link'}) async {
    final token = await _validToken();
    if (token == null) {
      throw StashApiError('Connect Spotify first, then this saves in one tap.');
    }
    SaveOutcome outcome;
    try {
      outcome = await api.saveTrack(accessToken: token, trackId: track.trackId);
    } on StashApiError catch (error) {
      if (error.statusCode != 401) rethrow;
      final refreshToken = spotify?.refreshToken;
      if (refreshToken == null) rethrow;
      final refreshed = await api.refresh(refreshToken);
      spotify = refreshed.copyWith(userName: spotify?.userName);
      _persistSpotify();
      outcome = await api.saveTrack(accessToken: refreshed.accessToken, trackId: track.trackId);
    }
    final entry = StashEntry(
      trackId: track.trackId,
      title: track.title,
      artist: track.artist,
      source: source,
      savedAt: DateTime.now(),
      albumArt: track.albumArt,
      spotifyUrl: track.spotifyUrl,
      genre: outcome.genre,
      playlistName: outcome.playlistName,
    );
    await addEntry(entry);
    return SaveRecord(outcome: outcome, entry: entry);
  }

  /// The stash already holding this Spotify track, if there is one.
  StashEntry? entryFor(String trackId) {
    for (final entry in history) {
      if (entry.trackId == trackId) return entry;
    }
    return null;
  }

  Future<void> addEntry(StashEntry entry) async {
    final next = [entry, ...history.where((item) => item.trackId != entry.trackId)];
    history = next;
    await _persistHistory();
  }

  Future<void> removeEntry(StashEntry entry) async {
    final token = await _validToken();
    if (token != null) {
      await api.removeTrack(accessToken: token, trackId: entry.trackId);
    }
    history = history.where((item) => item.trackId != entry.trackId).toList(growable: false);
    await _persistHistory();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await _prefs?.setString(_kTheme, switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  Future<void> setAutoAdd(bool value) async {
    autoAdd = value;
    notifyListeners();
    await _prefs?.setBool(_kAutoAdd, value);
  }

  Future<void> completeWelcome() async {
    seenWelcome = true;
    notifyListeners();
    await _prefs?.setBool(_kWelcome, true);
  }

  Future<void> clearHistory() async {
    history = const [];
    await _persistHistory();
  }

  Future<void> _persistHistory() async {
    notifyListeners();
    await _prefs?.setString(_kHistory, jsonEncode(history.map((e) => e.toJson()).toList()));
    await _refreshWidget();
  }

  /// The home screen widget shows the last three stashes, so it needs a nudge
  /// whenever the list changes. Android only; other platforms have no widget.
  Future<void> _refreshWidget() async {
    try {
      await _widgetChannel.invokeMethod<void>('refreshWidget');
    } catch (_) {
      // No widget host (or not Android): nothing to refresh.
    }
  }

  Future<void> _persistSpotify() async {
    notifyListeners();
    final account = spotify;
    if (account == null) {
      await _prefs?.remove(_kSpotify);
    } else {
      await _prefs?.setString(_kSpotify, jsonEncode(account.toJson()));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    api.dispose();
    super.dispose();
  }
}
