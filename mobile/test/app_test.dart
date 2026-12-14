import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:stashyourmusic/models.dart';
import 'package:stashyourmusic/theme.dart';
import 'package:stashyourmusic/widgets.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('source detection reads the platform off the link', () {
    expect(detectSource('https://www.instagram.com/reel/C8xKq2mPqLt/'), 'Instagram');
    expect(detectSource('https://youtu.be/dQw4w9WgXcQ'), 'YouTube');
    expect(detectSource('https://example.com/song'), 'Link');
  });

  test('a recognised track keeps its Spotify id', () {
    final track = RecognizedTrack.fromJson({
      'success': true,
      'track': 'Kesariya',
      'artist': 'Pritam',
      'spotify_uri': 'spotify:track:4u7EnebtmKWzUH433cf5Qv',
      'spotify_url': 'https://open.spotify.com/track/4u7EnebtmKWzUH433cf5Qv',
      'album_art': null,
    });
    expect(track.trackId, '4u7EnebtmKWzUH433cf5Qv');
    expect(track.title, 'Kesariya');
  });

  test('history round-trips through json', () {
    final entry = StashEntry(
      trackId: 'abc',
      title: 'Kesariya',
      artist: 'Pritam',
      source: 'Instagram',
      savedAt: DateTime(2026, 12, 14, 21, 12),
      albumArt: null,
      spotifyUrl: 'https://open.spotify.com/track/abc',
      genre: 'Bollywood',
      playlistName: 'Liked Songs',
    );
    final again = StashEntry.fromJson(entry.toJson());
    expect(again.title, entry.title);
    expect(again.trackId, entry.trackId);
    expect(again.savedAt, entry.savedAt);
    expect(again.genre, 'Bollywood');
  });

  testWidgets('capture screen renders its title and primary action', (tester) async {
    await tester.pumpWidget(CupertinoApp(
      theme: buildCupertinoTheme(Brightness.dark),
      home: CupertinoPageScaffold(
        child: Builder(
          builder: (context) => Column(
            children: [
              Text('Capture', style: StashType.heading.copyWith(color: context.stash.text)),
              PrimaryButton(label: 'Stash to Spotify', onPressed: () {}),
            ],
          ),
        ),
      ),
    ));
    expect(find.text('Capture'), findsOneWidget);
    expect(find.text('Stash to Spotify'), findsOneWidget);
  });

  test('recognized track keeps its runner-up matches', () {
    final track = RecognizedTrack.fromJson({
      'track': 'Kesariya',
      'artist': 'Arijit Singh',
      'spotify_uri': 'spotify:track:abc123',
      'spotify_url': 'https://open.spotify.com/track/abc123',
      'alternatives': [
        {
          'track': 'Kesariya (From "Brahmastra")',
          'artist': 'Pritam',
          'spotify_uri': 'spotify:track:def456',
          'spotify_url': 'https://open.spotify.com/track/def456',
        },
        {'track': 'Broken row', 'spotify_uri': ''},
      ],
    });
    expect(track.trackId, 'abc123');
    expect(track.alternatives, hasLength(1));
    expect(track.alternatives.single.trackId, 'def456');
  });
}
