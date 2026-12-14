import 'package:flutter/cupertino.dart';

/// The Stash palette, taken value for value from the web app's design tokens
/// (src/styles/stitch.css, Stash_New_Design_V1.4).
class StashColors {
  const StashColors({
    required this.surface,
    required this.lowest,
    required this.low,
    required this.container,
    required this.high,
    required this.highest,
    required this.text,
    required this.muted,
    required this.secondary,
    required this.primary,
    required this.action,
    required this.actionText,
    required this.outline,
    required this.error,
    required this.hairline,
  });

  final Color surface;
  final Color lowest;
  final Color low;
  final Color container;
  final Color high;
  final Color highest;
  final Color text;
  final Color muted;
  final Color secondary;
  final Color primary;
  final Color action;
  final Color actionText;
  final Color outline;
  final Color error;
  final Color hairline;

  static const dark = StashColors(
    surface: Color(0xFF131313),
    lowest: Color(0xFF0E0E0E),
    low: Color(0xFF1C1B1B),
    container: Color(0xFF201F1F),
    high: Color(0xFF2A2A2A),
    highest: Color(0xFF353534),
    text: Color(0xFFE5E2E1),
    muted: Color(0xFFBCCBB9),
    secondary: Color(0xFFC8C6C5),
    primary: Color(0xFF53E076),
    action: Color(0xFF1DB954),
    actionText: Color(0xFF004118),
    outline: Color(0xFF3D4A3D),
    error: Color(0xFFFFB4AB),
    hairline: Color(0x1FE5E2E1),
  );

  static const light = StashColors(
    surface: Color(0xFFF7F8F5),
    lowest: Color(0xFFEEF1EB),
    low: Color(0xFFFFFFFF),
    container: Color(0xFFF1F3EE),
    high: Color(0xFFE5E9E1),
    highest: Color(0xFFD9DFD5),
    text: Color(0xFF1B211B),
    muted: Color(0xFF52634F),
    secondary: Color(0xFF63705F),
    primary: Color(0xFF006E2D),
    action: Color(0xFF1DB954),
    actionText: Color(0xFF003914),
    outline: Color(0xFFC4CEC0),
    error: Color(0xFFA62A20),
    hairline: Color(0x241B211B),
  );
}

extension StashContext on BuildContext {
  StashColors get stash =>
      CupertinoTheme.brightnessOf(this) == Brightness.dark ? StashColors.dark : StashColors.light;
}

/// Plus Jakarta Sans, the typeface the web app uses. Bundled in the APK.
const String kStashFont = 'PlusJakartaSans';

class StashType {
  static const display = TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.08);
  static const heading = TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1.0, height: 1.12);
  static const sheetTitle = TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.2);
  static const title = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2, height: 1.35);
  static const body = TextStyle(fontSize: 14, height: 1.45);
  static const caption = TextStyle(fontSize: 12, height: 1.4);
  static const small = TextStyle(fontSize: 11, height: 1.4);
  static const label = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.9, height: 1.3);
}

/// iOS chrome, Stash colour and type. CupertinoThemeData carries the typeface
/// into every stock control (nav bar, tab bar, buttons, switches, pickers).
CupertinoThemeData buildCupertinoTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? StashColors.dark : StashColors.light;
  TextStyle s(TextStyle base) => base.copyWith(fontFamily: kStashFont);
  return CupertinoThemeData(
    brightness: brightness,
    primaryColor: c.action,
    scaffoldBackgroundColor: c.surface,
    barBackgroundColor: c.surface.withValues(alpha: 0.94),
    applyThemeToAll: true,
    textTheme: CupertinoTextThemeData(
      primaryColor: c.action,
      textStyle: s(StashType.body).copyWith(color: c.text),
      actionTextStyle: s(StashType.body).copyWith(color: c.action, fontWeight: FontWeight.w600),
      navTitleTextStyle: s(const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.3)).copyWith(color: c.text),
      navLargeTitleTextStyle: s(const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.0)).copyWith(color: c.text),
      navActionTextStyle: s(const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)).copyWith(color: c.action),
      tabLabelTextStyle: s(const TextStyle(fontSize: 10, fontWeight: FontWeight.w600)),
      pickerTextStyle: s(StashType.body).copyWith(color: c.text),
      dateTimePickerTextStyle: s(StashType.body).copyWith(color: c.text),
    ),
  );
}
