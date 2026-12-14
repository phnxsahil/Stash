import 'package:flutter/cupertino.dart';

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return CupertinoPageScaffold(
      backgroundColor: c.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const StashLogo(size: 26),
              const Spacer(),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Every song\nyou scroll\npast, '),
                    TextSpan(text: 'saved.', style: TextStyle(color: c.action)),
                  ],
                ),
                style: StashType.display.copyWith(color: c.text, fontSize: 38, height: 1.06),
              ),
              const SizedBox(height: 14),
              Text(
                'Paste an Instagram Reel or a YouTube link. Stash finds the track and drops it in your Spotify library.',
                style: StashType.caption.copyWith(color: c.muted, fontSize: 13),
              ),
              const SizedBox(height: 26),
              _feature(context, CupertinoIcons.link, 'Paste a Reel or YouTube link'),
              _feature(context, CupertinoIcons.waveform, 'Stash names the track'),
              _feature(context, CupertinoIcons.music_albums, 'It lands in your Spotify'),
              const Spacer(),
              PrimaryButton(
                label: app.connecting ? 'Opening Spotify…' : 'Connect Spotify',
                icon: CupertinoIcons.music_note,
                busy: app.connecting,
                onPressed: () async {
                  await app.completeWelcome();
                  await app.connectSpotify();
                },
              ),
              const SizedBox(height: 8),
              Center(
                child: GhostButton(
                  label: 'Look around first',
                  onPressed: () => app.completeWelcome(),
                ),
              ),
              if (app.connectionError != null) ...[
                const SizedBox(height: 10),
                Text(
                  app.connectionError!,
                  textAlign: TextAlign.center,
                  style: StashType.small.copyWith(color: c.error),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Spotify opens in your browser, then comes straight back here. You can also skip and connect later in Settings.',
                textAlign: TextAlign.center,
                style: StashType.small.copyWith(color: c.muted),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _feature(BuildContext context, IconData icon, String label) {
    final c = context.stash;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: c.container, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 16, color: c.primary),
          ),
          const SizedBox(width: 12),
          Text(label, style: StashType.caption.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
