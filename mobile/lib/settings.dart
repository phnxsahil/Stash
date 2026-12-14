import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show ThemeMode;

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return SingleChildScrollView(
      // The navigation bar floats over the body, so the title needs room to
      // clear it instead of scrolling under the header.
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Settings', style: StashType.heading.copyWith(color: c.text)),
          const SizedBox(height: 14),
          StashCard(
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: c.primary.withValues(alpha: 0.14), shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text('S', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.primary)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(app.spotify?.userName ?? 'Your Stash',
                          style: StashType.title.copyWith(color: c.text, fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(app.connected ? 'Spotify connected' : 'Not connected to Spotify',
                          style: StashType.small.copyWith(color: c.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SectionLabel('Spotify'),
                    const Spacer(),
                    StashBadge(
                      text: app.connected ? 'Connected' : 'Not connected',
                      connected: app.connected,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(CupertinoIcons.heart_fill, size: 16, color: c.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Default destination',
                              style: StashType.title.copyWith(color: c.text, fontSize: 12.5)),
                          const SizedBox(height: 2),
                          Text('Liked Songs', style: StashType.small.copyWith(color: c.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text('Auto-add top match',
                          style: StashType.body.copyWith(color: c.muted, fontSize: 12.5)),
                    ),
                    CupertinoSwitch(
                      value: app.autoAdd,
                      onChanged: app.setAutoAdd,
                      activeTrackColor: c.action,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (!app.connected)
                  PrimaryButton(
                    label: app.connecting ? 'Opening Spotify…' : 'Connect Spotify',
                    icon: CupertinoIcons.music_note,
                    busy: app.connecting,
                    onPressed: app.connecting ? null : app.connectSpotify,
                  )
                else
                  SecondaryButton(
                    label: 'Disconnect Spotify',
                    icon: CupertinoIcons.arrow_right_square,
                    tint: c.error,
                    onPressed: app.disconnectSpotify,
                  ),
                if (app.connectionError != null) ...[
                  const SizedBox(height: 10),
                  Text(app.connectionError!, style: StashType.small.copyWith(color: c.error)),
                ],
                const SizedBox(height: 8),
                Text(
                  'Saving needs a Spotify login. It opens Spotify in your browser and comes back to Stash.',
                  style: StashType.small.copyWith(color: c.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          StashCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel('Appearance'),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: c.container, borderRadius: BorderRadius.circular(999)),
                  child: Row(
                    children: [
                      for (final option in [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
                        Expanded(
                          child: GestureDetector(
                            onTap: () => app.setThemeMode(option),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              decoration: BoxDecoration(
                                color: app.themeMode == option ? c.low : const Color(0x00000000),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                switch (option) {
                                  ThemeMode.system => 'System',
                                  ThemeMode.light => 'Light',
                                  ThemeMode.dark => 'Dark',
                                },
                                style: StashType.small.copyWith(
                                  color: app.themeMode == option ? c.text : c.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          StashCard(
            child: Column(
              children: [
                _row(context, CupertinoIcons.share, 'Share sheet', 'Share a Reel straight from Instagram into Stash'),
                _row(context, CupertinoIcons.question_circle, 'Help', 'How recognition works'),
                _row(context, CupertinoIcons.info_circle, 'About Stash', 'Version 1.0.0 · Flutter'),
                _row(
                  context,
                  CupertinoIcons.delete,
                  'Clear history',
                  '${app.history.length} tracks kept on this phone',
                  tint: c.error,
                  onTap: () => _confirmClear(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle, {
    Color? tint,
    VoidCallback? onTap,
  }) {
    final c = context.stash;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: c.container, borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 16, color: tint ?? c.muted),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: StashType.title.copyWith(color: tint ?? c.text, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: StashType.small.copyWith(color: c.muted)),
                ],
              ),
            ),
            Icon(CupertinoIcons.chevron_forward, size: 16, color: c.muted),
          ],
        ),
      ),
    );
  }

  void _confirmClear(BuildContext context) {
    showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) {
        final c = dialogContext.stash;
        return CupertinoAlertDialog(
          title: Text('Clear history?', style: StashType.title.copyWith(color: c.text, fontFamily: kStashFont)),
          content: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'This only clears the list on this phone. The songs stay in your Spotify library.',
              style: StashType.small.copyWith(color: c.muted, fontFamily: kStashFont),
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text('Keep', style: TextStyle(color: c.muted, fontFamily: kStashFont)),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () {
                app.clearHistory();
                Navigator.of(dialogContext).pop();
              },
              child: Text('Clear', style: TextStyle(color: c.error, fontFamily: kStashFont)),
            ),
          ],
        );
      },
    );
  }
}
