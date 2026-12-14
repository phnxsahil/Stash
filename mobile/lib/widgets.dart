import 'package:flutter/cupertino.dart';

import 'theme.dart';

class StashLogo extends StatelessWidget {
  const StashLogo({super.key, this.size = 24, this.wordmark = true});
  final double size;
  final bool wordmark;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/logo.png', width: size, height: size, filterQuality: FilterQuality.high),
        if (wordmark) ...[
          const SizedBox(width: 7),
          Text('Stash',
              style: TextStyle(
                fontFamily: kStashFont,
                fontSize: size * 0.72,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: c.text,
              )),
        ],
      ],
    );
  }
}

class StashCard extends StatelessWidget {
  const StashCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color,
    this.borderRadius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.low,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: c.hairline, width: 0.5),
      ),
      child: child,
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.icon, this.color});
  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    final tint = color ?? c.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: tint),
          const SizedBox(width: 6),
        ],
        Text(text.toUpperCase(), style: StashType.label.copyWith(color: tint, fontFamily: kStashFont)),
      ],
    );
  }
}

class StashBadge extends StatelessWidget {
  const StashBadge({super.key, required this.text, this.connected = false});
  final String text;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: connected ? c.action : c.secondary,
              shape: BoxShape.circle,
              boxShadow: connected
                  ? [BoxShadow(color: c.action.withValues(alpha: 0.55), blurRadius: 6)]
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Text(text.toUpperCase(),
              style: StashType.label.copyWith(color: c.muted, fontSize: 9.5, fontFamily: kStashFont)),
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
    this.height = 50,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    final enabled = onPressed != null && !busy;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            gradient: const LinearGradient(
              colors: [Color(0xFF1DB954), Color(0xFF34E36A), Color(0xFF1DB954)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1DB954).withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const CupertinoActivityIndicator(radius: 9, color: Color(0xFF004118))
              else if (icon != null)
                Icon(icon, size: 20, color: c.actionText),
              if (busy || icon != null) const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                    fontFamily: kStashFont,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.actionText,
                    letterSpacing: 0.1,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, this.icon, this.onPressed, this.tint});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: tint ?? c.text),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                  fontFamily: kStashFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tint ?? c.text,
                )),
          ],
        ),
      ),
    );
  }
}

class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.icon, this.onPressed, this.color});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return GestureDetector(
      onTap: onPressed,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: color ?? c.muted),
              const SizedBox(width: 6),
            ],
            Text(label,
                style: TextStyle(
                  fontFamily: kStashFont,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color ?? c.muted,
                )),
          ],
        ),
      ),
    );
  }
}

class TrackArt extends StatelessWidget {
  const TrackArt({super.key, this.url, this.size = 46, this.radius = 10});
  final String? url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: c.highest,
        child: (url != null && url!.isNotEmpty)
            ? Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    Icon(CupertinoIcons.music_note, size: size * 0.4, color: c.muted),
              )
            : Icon(CupertinoIcons.music_note, size: size * 0.4, color: c.muted),
      ),
    );
  }
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.title,
    required this.artist,
    this.albumArt,
    this.trailing,
    this.onTap,
    this.savedTick = false,
    this.artSize = 46,
  });

  final String title;
  final String artist;
  final String? albumArt;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool savedTick;
  final double artSize;

  @override
  Widget build(BuildContext context) {
    final c = context.stash;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            TrackArt(url: albumArt, size: artSize),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: StashType.title.copyWith(
                              color: c.text,
                              fontSize: 14,
                              fontFamily: kStashFont,
                            )),
                      ),
                      if (savedTick) ...[
                        const SizedBox(width: 5),
                        Icon(CupertinoIcons.checkmark_seal_fill, size: 13, color: c.primary),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StashType.small.copyWith(color: c.muted, fontFamily: kStashFont)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// An iOS sheet: rounded top corners, a grabber, and the app's own colours.
Future<T?> showStashSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (sheetContext) {
      final c = sheetContext.stash;
      return Container(
        decoration: BoxDecoration(
          color: c.low,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: c.hairline, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(color: c.highest, borderRadius: BorderRadius.circular(999)),
              ),
              const SizedBox(height: 10),
              Flexible(child: builder(sheetContext)),
            ],
          ),
        ),
      );
    },
  );
}

String relativeTime(DateTime when) {
  final diff = DateTime.now().difference(when);
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'yesterday';
  return '${diff.inDays}d ago';
}

/// An iOS alert, used where a Material snackbar used to be.
void showStashAlert(BuildContext context, String message) {
  showCupertinoDialog<void>(
    context: context,
    builder: (dialogContext) => CupertinoAlertDialog(
      title: const Text('Stash'),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
