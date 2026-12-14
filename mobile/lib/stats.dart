import 'package:flutter/cupertino.dart';

import 'models.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.app});
  final AppState app;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  String _period = 'All time';

  List<StashEntry> get _entries {
    final now = DateTime.now();
    final days = switch (_period) {
      'Week' => 7,
      'Month' => 30,
      _ => 3650,
    };
    return widget.app.history
        .where((entry) => now.difference(entry.savedAt).inDays < days)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    final entries = _entries;
    final counts = List<int>.filled(7, 0);
    for (final entry in entries) {
      counts[entry.savedAt.weekday - 1] += 1;
    }
    final peak = counts.indexOf(counts.reduce((a, b) => a > b ? a : b));
    final total = entries.length;

    final sources = <String, int>{};
    for (final entry in entries) {
      sources[entry.source] = (sources[entry.source] ?? 0) + 1;
    }
    final genres = <String, int>{};
    for (final entry in entries) {
      final genre = entry.genre;
      if (genre == null || genre.isEmpty || genre == 'Unknown') continue;
      genres[genre] = (genres[genre] ?? 0) + 1;
    }
    final topGenres = genres.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final lateNight = entries.where((e) => e.savedAt.hour >= 23 || e.savedAt.hour < 4).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel('Sonic summary'),
          const SizedBox(height: 6),
          Text('Stats', style: StashType.heading.copyWith(color: c.text)),
          const SizedBox(height: 11),
          CupertinoSlidingSegmentedControl<String>(
            groupValue: _period,
            backgroundColor: c.high,
            thumbColor: c.action.withValues(alpha: 0.18),
            children: {
              for (final option in ['Week', 'Month', 'All time'])
                option: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                  child: Text(option,
                      style: StashType.label.copyWith(
                        fontSize: 10,
                        color: _period == option ? c.primary : c.muted,
                        fontFamily: kStashFont,
                      )),
                ),
            },
            onValueChanged: (value) => setState(() => _period = value ?? 'All time'),
          ),
          const SizedBox(height: 14),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Capture volume', icon: CupertinoIcons.waveform),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('$total',
                        style: StashType.display.copyWith(color: c.text, fontSize: 38, height: 1)),
                    const SizedBox(width: 7),
                    Text('tracks', style: StashType.small.copyWith(color: c.muted)),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 62,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3.5),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Container(
                                  height: 8 + (counts[i] / (counts.reduce((a, b) => a > b ? a : b) == 0 ? 1 : counts.reduce((a, b) => a > b ? a : b))) * 42,
                                  decoration: BoxDecoration(
                                    color: i == peak && counts[i] > 0 ? c.action : c.highest,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text('MTWTFSS'[i], style: StashType.small.copyWith(color: c.muted, fontSize: 8.5)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  total == 0 ? 'No dated captures in this period.' : 'Peak: ${['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][peak]} (${counts[peak]} tracks)',
                  style: StashType.small.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          StashCard(
            color: c.container,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: c.primary.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(12)),
                  child: Icon(CupertinoIcons.moon_stars_fill, size: 16, color: c.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Discovery insight', style: StashType.title.copyWith(color: c.text, fontSize: 12.5)),
                      const SizedBox(height: 4),
                      Text(
                        total == 0
                            ? 'Stash a few songs and this reads your pattern.'
                            : lateNight == 0
                                ? 'All $total of these landed before 11 PM. Daylight listener.'
                                : '$lateNight of your last $total saves landed after 11 PM. Your taste loosens up when the day ends.',
                        style: StashType.small.copyWith(color: c.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SectionLabel('Capture sources'),
                    const Spacer(),
                    Text('$total tracks', style: StashType.small.copyWith(color: c.muted)),
                  ],
                ),
                const SizedBox(height: 11),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Row(
                    children: [
                      for (final entry in sources.entries)
                        Expanded(
                          flex: entry.value,
                          child: Container(height: 5, color: entry.key == 'Instagram' ? c.action : c.highest),
                        ),
                      if (sources.isEmpty) Container(height: 5, color: c.highest),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                for (final entry in sources.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          entry.key == 'Instagram'
                              ? CupertinoIcons.camera
                              : entry.key == 'YouTube'
                                  ? CupertinoIcons.play_rectangle
                                  : CupertinoIcons.link,
                          size: 14,
                          color: c.muted,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            entry.key == 'Instagram'
                                ? 'Instagram Reels'
                                : entry.key == 'YouTube'
                                    ? 'YouTube'
                                    : entry.key,
                            style: StashType.title.copyWith(color: c.text, fontSize: 12),
                          ),
                        ),
                        Text('${entry.value}', style: StashType.small.copyWith(color: c.text, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                if (sources.isEmpty)
                  Text('Stash your first song to see the split.', style: StashType.small.copyWith(color: c.muted)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SectionLabel('Top genres'),
                    const Spacer(),
                    Text('Ranked', style: StashType.small.copyWith(color: c.muted)),
                  ],
                ),
                const SizedBox(height: 10),
                if (topGenres.isEmpty)
                  Text('Genres come from Spotify when a save succeeds.',
                      style: StashType.small.copyWith(color: c.muted))
                else
                  for (var i = 0; i < topGenres.length && i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 22,
                            child: Text('#${i + 1}',
                                style: StashType.small.copyWith(
                                  color: i == 0 ? c.primary : c.muted,
                                  fontWeight: FontWeight.w700,
                                )),
                          ),
                          Expanded(
                            child: Text(topGenres[i].key,
                                style: StashType.title.copyWith(color: c.text, fontSize: 12.5)),
                          ),
                          Text('${topGenres[i].value} tracks',
                              style: StashType.small.copyWith(color: c.muted)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
