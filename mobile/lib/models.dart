/// Data the app keeps and sends around.
library;

class RecognizedTrack {
  const RecognizedTrack({
    required this.title,
    required this.artist,
    required this.spotifyUri,
    required this.spotifyUrl,
    this.albumArt,
    this.previewUrl,
    this.confidence = 0.99,
    this.alternatives = const [],
  });

  final String title;
  final String artist;
  final String spotifyUri;
  final String spotifyUrl;
  final String? albumArt;
  final String? previewUrl;
  final double confidence;

  /// Runner-up matches from the same recognition, best first. Empty when the
  /// backend only had one plausible answer.
  final List<RecognizedTrack> alternatives;

  /// Spotify track ids are the last segment of `spotify:track:<id>`.
  String get trackId => spotifyUri.split(':').last;

  factory RecognizedTrack.fromJson(Map<String, dynamic> json) {
    final uri = (json['spotify_uri'] as String?) ?? '';
    return RecognizedTrack(
      title: (json['track'] as String?) ?? 'Unknown track',
      artist: (json['artist'] as String?) ?? 'Unknown artist',
      spotifyUri: uri,
      spotifyUrl: (json['spotify_url'] as String?) ?? '',
      albumArt: json['album_art'] as String?,
      previewUrl: json['preview_url'] as String?,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.99,
      alternatives: (json['alternatives'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(RecognizedTrack.fromJson)
          .where((track) => track.spotifyUri.isNotEmpty)
          .toList(growable: false),
    );
  }
}

class SaveOutcome {
  const SaveOutcome({required this.playlistName, this.genre});
  final String playlistName;
  final String? genre;
}

class SaveRecord {
  const SaveRecord({required this.outcome, required this.entry});
  final SaveOutcome outcome;
  final StashEntry entry;
}

class StashEntry {
  const StashEntry({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.source,
    required this.savedAt,
    this.albumArt,
    this.spotifyUrl,
    this.genre,
    this.playlistName,
  });

  final String trackId;
  final String title;
  final String artist;
  final String source;
  final DateTime savedAt;
  final String? albumArt;
  final String? spotifyUrl;
  final String? genre;
  final String? playlistName;

  StashEntry copyWith({String? genre, String? playlistName, String? spotifyUrl}) => StashEntry(
        trackId: trackId,
        title: title,
        artist: artist,
        source: source,
        savedAt: savedAt,
        albumArt: albumArt,
        spotifyUrl: spotifyUrl ?? this.spotifyUrl,
        genre: genre ?? this.genre,
        playlistName: playlistName ?? this.playlistName,
      );

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'title': title,
        'artist': artist,
        'source': source,
        'savedAt': savedAt.toIso8601String(),
        'albumArt': albumArt,
        'spotifyUrl': spotifyUrl,
        'genre': genre,
        'playlistName': playlistName,
      };

  factory StashEntry.fromJson(Map<String, dynamic> json) => StashEntry(
        trackId: (json['trackId'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        artist: (json['artist'] as String?) ?? '',
        source: (json['source'] as String?) ?? 'Link',
        savedAt: DateTime.tryParse((json['savedAt'] as String?) ?? '') ?? DateTime.now(),
        albumArt: json['albumArt'] as String?,
        spotifyUrl: json['spotifyUrl'] as String?,
        genre: json['genre'] as String?,
        playlistName: json['playlistName'] as String?,
      );
}

class SpotifyAccount {
  const SpotifyAccount({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.userName,
  });

  final String accessToken;
  final DateTime expiresAt;
  final String? refreshToken;
  final String? userName;

  bool get expired => DateTime.now().isAfter(expiresAt.subtract(const Duration(seconds: 30)));

  SpotifyAccount copyWith({String? accessToken, DateTime? expiresAt, String? refreshToken, String? userName}) =>
      SpotifyAccount(
        accessToken: accessToken ?? this.accessToken,
        expiresAt: expiresAt ?? this.expiresAt,
        refreshToken: refreshToken ?? this.refreshToken,
        userName: userName ?? this.userName,
      );

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        'expiresAt': expiresAt.toIso8601String(),
        'refreshToken': refreshToken,
        'userName': userName,
      };

  factory SpotifyAccount.fromJson(Map<String, dynamic> json) => SpotifyAccount(
        accessToken: (json['accessToken'] as String?) ?? '',
        expiresAt: DateTime.tryParse((json['expiresAt'] as String?) ?? '') ?? DateTime.now(),
        refreshToken: json['refreshToken'] as String?,
        userName: json['userName'] as String?,
      );
}

/// Which platform a pasted link came from. Used for the badge and the stats split.
String detectSource(String rawUrl) {
  final url = rawUrl.toLowerCase();
  if (url.contains('instagram.com')) return 'Instagram';
  if (url.contains('youtube.com') || url.contains('youtu.be')) return 'YouTube';
  return 'Link';
}
