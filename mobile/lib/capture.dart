import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.app});
  final AppState app;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  final TextEditingController _controller = TextEditingController();
  final ValueNotifier<int> _stage = ValueNotifier<int>(0);
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_onAppChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeSharedLink());
  }

  void _onAppChanged() {
    if (widget.app.pendingSharedLink != null && !_busy) _consumeSharedLink();
  }

  Future<void> _consumeSharedLink() async {
    final link = widget.app.takePendingSharedLink();
    if (link == null || !mounted || _busy) return;
    _controller.text = link;
    setState(() {});
    await _submit();
  }

  @override
  void dispose() {
    widget.app.removeListener(_onAppChanged);
    _controller.dispose();
    _stage.dispose();
    super.dispose();
  }

  bool get _looksValid {
    final url = _controller.text.trim().toLowerCase();
    return url.contains('instagram.com') || url.contains('youtube.com') || url.contains('youtu.be');
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      setState(() => _error = 'Nothing on the clipboard yet.');
      return;
    }
    _controller.text = text;
    setState(() => _error = null);
  }

  Future<void> _submit() async {
    final url = _controller.text.trim();
    if (url.isEmpty) {
      setState(() => _error = 'Paste an Instagram or YouTube link first.');
      return;
    }
    if (!_looksValid) {
      setState(() => _error = 'That does not look like an Instagram or YouTube link.');
      return;
    }

    final app = widget.app;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    _stage.value = 0;

    showCupertinoModalPopup<void>(
      context: context,
      barrierDismissible: false,
      builder: (sheetContext) => _ProcessingSheet(stage: _stage),
    );

    RecognizedTrack track;
    try {
      _stage.value = 1;
      track = await app.recognize(url);
    } on StashApiError catch (error) {
      if (mounted) {
        navigator.pop();
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
      return;
    }

    if (!mounted) return;

    // Multi-match: when the recogniser offered more than one plausible track,
    // let the person pick before anything gets saved.
    if (track.alternatives.isNotEmpty) {
      navigator.pop();
      setState(() => _busy = false);
      final picked = await _showPickerSheet(track);
      if (picked == null) return;
      track = picked;
    }

    if (!app.connected) {
      navigator.pop();
      setState(() => _busy = false);
      await _showMatchSheet(track, source: detectSource(url));
      return;
    }

    // Duplicate guard: the same Spotify track is already in his stash.
    final existing = app.entryFor(track.trackId);
    if (existing != null) {
      navigator.pop();
      setState(() => _busy = false);
      final saveAgain = await _showDuplicateSheet(existing);
      if (!saveAgain) return;
      _stage.value = 2;
      try {
        final record = await app.saveTrack(track, source: detectSource(url));
        if (!mounted) return;
        _controller.clear();
        await _showSavedSheet(track, record);
      } on StashApiError catch (error) {
        if (mounted) showStashAlert(context, error.message);
      }
      return;
    }

    if (app.autoAdd) {
      _stage.value = 2;
      try {
        final record = await app.saveTrack(track, source: detectSource(url));
        if (!mounted) return;
        navigator.pop();
        setState(() => _busy = false);
        _controller.clear();
        await _showSavedSheet(track, record);
      } on StashApiError catch (error) {
        if (!mounted) return;
        navigator.pop();
        setState(() => _busy = false);
        showStashAlert(context, error.message);
        await _showMatchSheet(track, source: detectSource(url));
      }
      return;
    }

    navigator.pop();
    setState(() => _busy = false);
    await _showMatchSheet(track, source: detectSource(url));
  }

  /// Returns true when he wants to save it again anyway.
  Future<bool> _showDuplicateSheet(StashEntry existing) async {
    final result = await showStashSheet<bool>(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StashBadge(text: 'Already stashed', connected: true),
            const SizedBox(height: 12),
            Row(
              children: [
                TrackArt(url: existing.albumArt, size: 60, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(existing.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.sheetTitle.copyWith(color: c.text, fontSize: 17)),
                      const SizedBox(height: 3),
                      Text('${existing.artist} · saved ${relativeTime(existing.savedAt)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.small.copyWith(color: c.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Open the one you have',
              icon: CupertinoIcons.arrow_up_right_square,
              onPressed: () {
                if (existing.spotifyUrl != null) {
                  launchUrl(Uri.parse(existing.spotifyUrl!), mode: LaunchMode.externalApplication);
                }
                Navigator.of(sheetContext).pop(false);
              },
            ),
            const SizedBox(height: 6),
            Center(
              child: GhostButton(
                label: 'Save it again anyway',
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
            ),
          ],
        ),
      );
    });
    return result ?? false;
  }

  /// Shown when the recogniser returned more than one plausible track.
  /// Returns the chosen track, or null if the person backed out.
  Future<RecognizedTrack?> _showPickerSheet(RecognizedTrack best) {
    final options = <RecognizedTrack>[best, ...best.alternatives];
    return showStashSheet<RecognizedTrack>(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Which one is it?',
                style: StashType.sheetTitle.copyWith(color: c.text)),
            const SizedBox(height: 4),
            Text('${options.length} possible matches. Pick the right track.',
                style: StashType.caption.copyWith(color: c.muted)),
            const SizedBox(height: 14),
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () => Navigator.of(sheetContext).pop(options[i]),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: i == 0 ? c.container : c.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: i == 0 ? c.primary.withOpacity(0.5) : c.hairline),
                  ),
                  child: Row(
                    children: [
                      TrackArt(url: options[i].albumArt, size: 52, radius: 10),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(options[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: StashType.body.copyWith(color: c.text)),
                            const SizedBox(height: 2),
                            Text(options[i].artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    StashType.caption.copyWith(color: c.muted)),
                          ],
                        ),
                      ),
                      if (i == 0)
                        Text('BEST',
                            style: StashType.label
                                .copyWith(color: c.primary, fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.of(sheetContext).pop(),
              child: Text('None of these',
                  style: StashType.caption.copyWith(color: c.muted)),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _showMatchSheet(RecognizedTrack track, {required String source}) async {
    final app = widget.app;
    await showStashSheet<void>(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StashBadge(text: 'Match found', connected: true),
                const Spacer(),
                Text('${(track.confidence * 100).round()}% MATCH',
                    style: StashType.label.copyWith(color: c.primary)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                TrackArt(url: track.albumArt, size: 76, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.sheetTitle.copyWith(color: c.text)),
                      const SizedBox(height: 4),
                      Text(track.artist,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StashType.caption.copyWith(color: c.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (app.connected)
              PrimaryButton(
                label: 'Save to Liked Songs',
                icon: CupertinoIcons.heart_fill,
                onPressed: () async {
                  final navigator = Navigator.of(sheetContext);
                                navigator.pop();
                  _stage.value = 2;
                  try {
                    final outcome = await app.saveTrack(track, source: source);
                    if (!mounted) return;
                    _controller.clear();
                    await _showSavedSheet(track, outcome);
                  } on StashApiError catch (error) {
                    showStashAlert(context, error.message);
                  }
                },
              )
            else
              PrimaryButton(
                label: 'Connect Spotify to save',
                icon: CupertinoIcons.music_note,
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await app.connectSpotify();
                },
              ),
            const SizedBox(height: 6),
            Row(
              children: [
                GhostButton(label: 'Not this one', onPressed: () => Navigator.of(sheetContext).pop()),
                const Spacer(),
                GhostButton(
                  label: 'Open in Spotify',
                  color: c.text,
                  onPressed: track.spotifyUrl.isEmpty
                      ? null
                      : () => launchUrl(Uri.parse(track.spotifyUrl), mode: LaunchMode.externalApplication),
                ),
              ],
            ),
            if (!app.connected) ...[
              const SizedBox(height: 6),
              Text(
                'Spotify sign-in opens in your browser and comes back here. After connecting, tap Stash to Spotify again.',
                style: StashType.small.copyWith(color: c.muted),
              ),
            ],
          ],
        ),
      );
    });
  }

  Future<void> _showSavedSheet(RecognizedTrack track, SaveRecord record) async {
    await showStashSheet<void>(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: c.action.withValues(alpha: 0.16), shape: BoxShape.circle),
              child: Icon(CupertinoIcons.checkmark, size: 26, color: c.primary),
            ),
            const SizedBox(height: 14),
            Text('Saved to ${record.outcome.playlistName}',
                textAlign: TextAlign.center, style: StashType.sheetTitle.copyWith(color: c.text)),
            const SizedBox(height: 4),
            Text('${track.title} · ${track.artist}',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: StashType.caption.copyWith(color: c.muted)),
            const SizedBox(height: 16),
            StashCard(
              color: c.container,
              padding: const EdgeInsets.all(11),
              child: TrackRow(
                title: track.title,
                artist: 'Saved just now',
                albumArt: track.albumArt,
                artSize: 40,
                savedTick: true,
                trailing: Icon(CupertinoIcons.arrow_up_right_square, size: 18, color: c.primary),
                onTap: () => launchUrl(Uri.parse(track.spotifyUrl), mode: LaunchMode.externalApplication),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(label: 'Done', onPressed: () => Navigator.of(sheetContext).pop()),
            const SizedBox(height: 2),
            Center(
              child: GhostButton(
                label: 'Undo',
                icon: CupertinoIcons.arrow_uturn_left,
                color: c.muted,
                onPressed: () async {
                  final navigator = Navigator.of(sheetContext);
                  try {
                    await widget.app.removeEntry(record.entry);
                    navigator.pop();
                    if (mounted) showStashAlert(context, 'Removed from ${record.outcome.playlistName}.');
                  } on StashApiError catch (error) {
                    if (mounted) showStashAlert(context, error.message);
                  }
                },
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.app.autoAdd
                  ? 'Auto-add is on, so next time it saves without asking.'
                  : 'Auto-add is off, so you get to pick the match each time.',
              textAlign: TextAlign.center,
              style: StashType.small.copyWith(color: c.muted),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    final source = detectSource(_controller.text);
    final recent = widget.app.history.isNotEmpty ? widget.app.history.first : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Capture', style: StashType.heading.copyWith(color: c.text)),
              const Spacer(),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.container, shape: BoxShape.circle),
                child: Icon(CupertinoIcons.dot_radiowaves_left_right, size: 18, color: c.primary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('Paste an Instagram Reel or YouTube link and it saves to Spotify.',
              style: StashType.caption.copyWith(color: c.muted)),
          const SizedBox(height: 16),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SectionLabel('Source link'),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        children: [
                          _platformDot(CupertinoIcons.camera, source == 'Instagram', c),
                          const SizedBox(width: 2),
                          _platformDot(CupertinoIcons.play_rectangle, source == 'YouTube', c),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  height: 48,
                  padding: const EdgeInsets.only(left: 12, right: 6),
                  decoration: BoxDecoration(color: c.container, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      Icon(CupertinoIcons.link, size: 18, color: c.primary),
                      const SizedBox(width: 9),
                      Expanded(
                        child: CupertinoTextField(
                          controller: _controller,
                          enabled: !_busy,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.go,
                          onSubmitted: (_) => _submit(),
                          onChanged: (_) => setState(() {}),
                          style: StashType.caption.copyWith(
                            color: c.text,
                            fontSize: 12.5,
                            fontFamily: kStashFont,
                          ),
                          placeholder: 'Paste an Instagram or YouTube link',
                          placeholderStyle: StashType.caption.copyWith(
                            color: c.secondary,
                            fontFamily: kStashFont,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                      if (_controller.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _controller.clear();
                            setState(() {});
                          },
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(color: c.highest, shape: BoxShape.circle),
                            child: Icon(CupertinoIcons.xmark, size: 12, color: c.muted),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GhostButton(
                      label: 'Paste from clipboard',
                      icon: CupertinoIcons.doc_on_clipboard,
                      color: c.primary,
                      onPressed: _busy ? null : _paste,
                    ),
                    const Spacer(),
                    if (source != 'Link')
                      StashBadge(
                        text: source == 'Instagram' ? 'Instagram Reel' : 'YouTube link',
                        connected: true,
                      ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: StashType.small.copyWith(color: c.error)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 15),
          SectionLabel('Destination'),
          const SizedBox(height: 7),
          StashCard(
            color: c.container,
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(13)),
                  child: Icon(CupertinoIcons.heart_fill, size: 19, color: c.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Liked Songs', style: StashType.title.copyWith(color: c.text, fontSize: 13.5)),
                      const SizedBox(height: 2),
                      Text('Default library collection', style: StashType.small.copyWith(color: c.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          PrimaryButton(
            label: _busy ? 'Finding your song…' : 'Stash to Spotify',
            icon: CupertinoIcons.bolt_fill,
            busy: _busy,
            onPressed: _busy ? null : _submit,
          ),
          const SizedBox(height: 15),
          StashCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    SectionLabel('Recent stash', icon: CupertinoIcons.clock, color: c.primary),
                    const Spacer(),
                    if (recent != null)
                      Text(relativeTime(recent.savedAt), style: StashType.small.copyWith(color: c.muted)),
                  ],
                ),
                if (recent == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('Your next discovery will appear here.',
                        style: StashType.small.copyWith(color: c.muted)),
                  )
                else
                  TrackRow(
                    title: recent.title,
                    artist: recent.artist,
                    albumArt: recent.albumArt,
                    savedTick: true,
                    artSize: 44,
                    trailing: Icon(CupertinoIcons.arrow_up_right_square, size: 15, color: c.primary),
                    onTap: recent.spotifyUrl == null
                        ? null
                        : () => launchUrl(Uri.parse(recent.spotifyUrl!), mode: LaunchMode.externalApplication),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.lowest, borderRadius: BorderRadius.circular(18)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: c.high, shape: BoxShape.circle),
                  child: Icon(CupertinoIcons.share, size: 13, color: c.muted),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Copy a Reel or YouTube link, then tap Paste from clipboard here. Android share-sheet capture lands in the next build.',
                    style: StashType.small.copyWith(color: c.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _platformDot(IconData icon, bool active, StashColors c) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(color: active ? c.lowest : const Color(0x00000000), shape: BoxShape.circle),
      child: Icon(icon, size: 13, color: active ? c.primary : c.secondary),
    );
  }
}

class _ProcessingSheet extends StatelessWidget {
  const _ProcessingSheet({required this.stage});
  final ValueNotifier<int> stage;

  static const _labels = ['Reading the link', 'Identifying the track', 'Saving to Spotify'];

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return Container(
      decoration: BoxDecoration(
        color: c.low,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: c.highest, borderRadius: BorderRadius.circular(999)),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(CupertinoIcons.waveform, size: 22, color: c.primary),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('WORKING', style: StashType.label.copyWith(color: c.primary)),
                      const SizedBox(height: 3),
                      Text('Finding your song', style: StashType.title.copyWith(color: c.text, fontSize: 15)),
                      Text('Usually under 10 seconds', style: StashType.small.copyWith(color: c.muted)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ValueListenableBuilder<int>(
                valueListenable: stage,
                builder: (context, value, _) => Column(
                  children: [
                    for (var i = 0; i < _labels.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          children: [
                            _stageMark(i, value, c),
                            const SizedBox(width: 11),
                            Text(
                              _labels[i],
                              style: StashType.body.copyWith(
                                color: i == value ? c.text : c.muted,
                                fontWeight: i == value ? FontWeight.w700 : FontWeight.w500,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Text('You can leave the app. The stash finishes in the background.',
                  style: StashType.small.copyWith(color: c.muted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stageMark(int index, int current, StashColors c) {
    if (index < current) {
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(color: c.action.withValues(alpha: 0.18), shape: BoxShape.circle),
        child: Icon(CupertinoIcons.checkmark, size: 13, color: c.primary),
      );
    }
    if (index == current) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CupertinoActivityIndicator(radius: 8, color: c.action),
      );
    }
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.highest, width: 1.5)),
    );
  }
}
