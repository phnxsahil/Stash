import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.app});
  final AppState app;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  String _filter = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<StashEntry> get _visible {
    final query = _search.text.trim().toLowerCase();
    return widget.app.history.where((entry) {
      final matchesFilter = _filter == 'All' || entry.source == _filter;
      final matchesQuery = query.isEmpty ||
          entry.title.toLowerCase().contains(query) ||
          entry.artist.toLowerCase().contains(query);
      return matchesFilter && matchesQuery;
    }).toList(growable: false);
  }

  String _dayLabel(DateTime when) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(when.year, when.month, when.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return '$diff days ago';
    return '${when.day}/${when.month}/${when.year}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    final entries = _visible;
    final grouped = <String, List<StashEntry>>{};
    for (final entry in entries) {
      grouped.putIfAbsent(_dayLabel(entry.savedAt), () => []).add(entry);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Library', style: StashType.heading.copyWith(color: c.text)),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text('${widget.app.history.length} tracks',
                    style: StashType.small.copyWith(color: c.muted, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: c.container, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(CupertinoIcons.search, size: 16, color: c.muted),
                const SizedBox(width: 9),
                Expanded(
                  child: CupertinoTextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: StashType.caption.copyWith(
                      color: c.text,
                      fontSize: 12.5,
                      fontFamily: kStashFont,
                    ),
                    placeholder: 'Search your stash',
                    placeholderStyle: StashType.caption.copyWith(
                      color: c.secondary,
                      fontFamily: kStashFont,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
          child: CupertinoSlidingSegmentedControl<String>(
            groupValue: _filter,
            backgroundColor: c.high,
            thumbColor: c.action.withValues(alpha: 0.18),
            children: {
              for (final option in ['All', 'Instagram', 'YouTube'])
                option: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                  child: Text(option,
                      style: StashType.label.copyWith(
                        fontSize: 10,
                        color: _filter == option ? c.primary : c.muted,
                        fontFamily: kStashFont,
                      )),
                ),
            },
            onValueChanged: (value) => setState(() => _filter = value ?? 'All'),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.music_albums, size: 34, color: c.highest),
                        const SizedBox(height: 12),
                        Text('Nothing here yet', style: StashType.title.copyWith(color: c.text)),
                        const SizedBox(height: 4),
                        Text('Paste a Reel or YouTube link on Capture and it lands here.',
                            textAlign: TextAlign.center, style: StashType.small.copyWith(color: c.muted)),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                  children: [
                    for (final group in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 2),
                        child: SectionLabel(group.key),
                      ),
                      for (final entry in group.value)
                        TrackRow(
                          title: entry.title,
                          artist: entry.artist,
                          albumArt: entry.albumArt,
                          savedTick: true,
                          trailing: Row(
                            children: [
                              Icon(
                                entry.source == 'Instagram'
                                    ? CupertinoIcons.camera
                                    : entry.source == 'YouTube'
                                        ? CupertinoIcons.play_rectangle
                                        : CupertinoIcons.link,
                                size: 14,
                                color: c.muted,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${entry.savedAt.hour.toString().padLeft(2, '0')}:${entry.savedAt.minute.toString().padLeft(2, '0')}',
                                style: StashType.small.copyWith(color: c.muted),
                              ),
                            ],
                          ),
                          onTap: () => _openDetail(entry),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  void _openDetail(StashEntry entry) {
    showStashSheet<void>(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrackArt(url: entry.albumArt, size: 92, radius: 16),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.sheetTitle.copyWith(color: c.text)),
                      const SizedBox(height: 4),
                      Text(entry.artist,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.caption.copyWith(color: c.muted)),
                      const SizedBox(height: 9),
                      Wrap(
                        spacing: 6,
                        children: [
                          StashBadge(text: 'Spotify', connected: true),
                          if (entry.genre != null && entry.genre!.isNotEmpty)
                            StashBadge(text: entry.genre!),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _metaRow('Source', entry.source == 'Link' ? 'Pasted link' : '${entry.source} link', c),
            _metaRow('Saved', relativeTime(entry.savedAt), c),
            _metaRow('Destination', entry.playlistName ?? 'Liked Songs', c),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Open in Spotify',
              icon: CupertinoIcons.arrow_up_right_square,
              onPressed: entry.spotifyUrl == null
                  ? null
                  : () => launchUrl(Uri.parse(entry.spotifyUrl!), mode: LaunchMode.externalApplication),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Copy link',
                    icon: CupertinoIcons.link,
                    onPressed: entry.spotifyUrl == null
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: entry.spotifyUrl!));
                            if (sheetContext.mounted) {
                              showStashAlert(sheetContext, 'Spotify link copied.');
                            }
                          },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SecondaryButton(
                    label: 'Remove',
                    icon: CupertinoIcons.delete,
                    tint: c.error,
                    onPressed: () async {
                      final navigator = Navigator.of(sheetContext);
                      try {
                        await widget.app.removeEntry(entry);
                        navigator.pop();
                      } on StashApiError catch (error) {
                        if (mounted) showStashAlert(context, error.message);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    });
  }

  Widget _metaRow(String label, String value, StashColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.hairline))),
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Text(label, style: StashType.small.copyWith(color: c.muted)),
            const Spacer(),
            Text(value, style: StashType.small.copyWith(color: c.text, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
