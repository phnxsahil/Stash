import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class StashApiError implements Exception {
  StashApiError(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Talks to the same FastAPI backend the web app uses.
/// Nothing here is web-specific: /recognize is open and rate limited per IP,
/// and the Spotify calls take an access token in the body.
class StashApi {
  StashApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? defaultBaseUrl;

  static const String defaultBaseUrl =
      String.fromEnvironment('STASH_API_URL', defaultValue: 'https://stash-jxhc.onrender.com');

  final http.Client _client;
  final String _baseUrl;

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw StashApiError(
        'The recognizer did not answer in time. The free server sleeps; try once more.',
      );
    } catch (_) {
      throw StashApiError('No connection. Check your internet and try again.');
    }

    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504 ||
        response.statusCode == 522 ||
        response.statusCode == 524) {
      throw StashApiError('The recognizer is waking up. Give it 20 seconds and try again.');
    }

    Map<String, dynamic> decoded = const {};
    if (response.body.isNotEmpty) {
      try {
        final value = jsonDecode(response.body);
        if (value is Map<String, dynamic>) decoded = value;
      } catch (_) {
        // Not JSON: fall through to the status check with a generic message.
      }
    }

    if (response.statusCode >= 400) {
      throw StashApiError(
        _detailOf(decoded) ?? 'Something went wrong (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  String? _detailOf(Map<String, dynamic> body) {
    final detail = body['detail'];
    if (detail is String && detail.trim().isNotEmpty) return detail.trim();
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] is String) return first['msg'] as String;
    }
    final error = body['error'];
    if (error is String && error.trim().isNotEmpty) return error.trim();
    return null;
  }

  Future<RecognizedTrack> recognize(String url) async {
    final body = await _post(
      '/recognize',
      {'url': url},
      timeout: const Duration(seconds: 90),
    );
    if (body['success'] != true) {
      throw StashApiError(_detailOf(body) ?? 'Could not identify the song in that link.');
    }
    return RecognizedTrack.fromJson(body);
  }

  Future<SaveOutcome> saveTrack({
    required String accessToken,
    required String trackId,
    String playlistId = '1',
  }) async {
    final body = await _post('/save_track', {
      'token': accessToken,
      'track_id': trackId,
      'playlist_id': playlistId,
    }, timeout: const Duration(seconds: 45));
    if (body['success'] != true) {
      throw StashApiError(_detailOf(body) ?? 'Spotify did not accept the save.');
    }
    return SaveOutcome(
      playlistName: (body['playlist_name'] as String?) ?? 'Liked Songs',
      genre: body['genre'] as String?,
    );
  }

  Future<void> removeTrack({
    required String accessToken,
    required String trackId,
    String playlistId = '1',
  }) async {
    await _post('/remove_track', {
      'token': accessToken,
      'track_id': trackId,
      'playlist_id': playlistId,
    }, timeout: const Duration(seconds: 45));
  }

  Future<SpotifyAccount> refresh(String refreshToken) async {
    final body = await _post('/refresh_token', {'refresh_token': refreshToken});
    final token = (body['access_token'] ?? body['token']) as String?;
    if (token == null || token.isEmpty) {
      throw StashApiError('Spotify needs to be connected again.');
    }
    final expiresIn = (body['expires_in'] as num?)?.toInt() ?? 3600;
    return SpotifyAccount(
      accessToken: token,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }

  void dispose() => _client.close();
}
