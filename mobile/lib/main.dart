import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show ThemeMode;

import 'capture.dart';
import 'library.dart';
import 'settings.dart';
import 'stats.dart';
import 'store.dart';
import 'theme.dart';
import 'welcome.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final app = AppState();
  await app.load();
  runApp(StashApp(app: app));
}

class StashApp extends StatelessWidget {
  const StashApp({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
        final brightness = switch (app.themeMode) {
          ThemeMode.light => Brightness.light,
          ThemeMode.dark => Brightness.dark,
          ThemeMode.system => platformBrightness,
        };
        return CupertinoApp(
          title: 'Stash',
          debugShowCheckedModeBanner: false,
          theme: buildCupertinoTheme(brightness),
          home: app.seenWelcome ? HomeShell(app: app) : WelcomeScreen(app: app),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.app});
  final AppState app;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return CupertinoTabScaffold(
      tabBar: CupertinoTabBar(
        backgroundColor: c.surface,
        activeColor: c.primary,
        inactiveColor: c.muted,
        border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
        height: 52,
        items: const [
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.dot_radiowaves_left_right), label: 'Capture'),
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.music_albums), label: 'Library'),
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.chart_bar_alt_fill), label: 'Stats'),
          BottomNavigationBarItem(icon: Icon(CupertinoIcons.slider_horizontal_3), label: 'Settings'),
        ],
        onTap: (index) => setState(() => _index = index),
        currentIndex: _index,
      ),
      tabBuilder: (context, index) => CupertinoTabView(
        builder: (context) {
          final page = switch (index) {
            0 => CaptureScreen(app: widget.app),
            1 => LibraryScreen(app: widget.app),
            2 => StatsScreen(app: widget.app),
            _ => SettingsScreen(app: widget.app),
          };
          return CupertinoPageScaffold(
            backgroundColor: c.surface,
            navigationBar: CupertinoNavigationBar(
              backgroundColor: c.surface.withValues(alpha: 0.94),
              border: Border(bottom: BorderSide(color: c.hairline, width: 0.5)),
              middle: const StashLogo(size: 22),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StashBadge(
                    text: widget.app.connected ? 'Spotify connected' : 'Not connected',
                    connected: widget.app.connected,
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _openAccountSheet(context),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c.primary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text('S',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.primary)),
                    ),
                  ),
                ],
              ),
            ),
            child: SafeArea(child: page),
          );
        },
      ),
    );
  }

  void _openAccountSheet(BuildContext context) {
    showStashSheet(context, (sheetContext) {
      final c = sheetContext.stash;
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your Stash', style: StashType.sheetTitle.copyWith(color: c.text)),
            const SizedBox(height: 3),
            Text(widget.app.spotify?.userName ?? 'Not signed in to Spotify',
                style: StashType.caption.copyWith(color: c.muted)),
            const SizedBox(height: 8),
            _AccountRow(
              label: 'Dark mode',
              trailing: CupertinoSwitch(
                value: widget.app.themeMode == ThemeMode.dark ||
                    (widget.app.themeMode == ThemeMode.system &&
                        MediaQuery.platformBrightnessOf(sheetContext) == Brightness.dark),
                activeTrackColor: c.action,
                onChanged: (v) => widget.app.setThemeMode(v ? ThemeMode.dark : ThemeMode.light),
              ),
            ),
            _AccountRow(
              label: 'Auto-add top match',
              trailing: CupertinoSwitch(
                value: widget.app.autoAdd,
                activeTrackColor: c.action,
                onChanged: widget.app.setAutoAdd,
              ),
            ),
            const SizedBox(height: 6),
            CupertinoButton(
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              onPressed: () {
                Navigator.of(sheetContext).pop();
                widget.app.disconnectSpotify();
              },
              child: Text('Log out of Spotify', style: StashType.body.copyWith(color: c.error)),
            ),
          ],
        ),
      );
    });
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.label, required this.trailing});
  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          Expanded(child: Text(label, style: StashType.body.copyWith(color: c.text))),
          trailing,
        ],
      ),
    );
  }
}
