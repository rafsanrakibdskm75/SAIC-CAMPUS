import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';
import '../../l10n/app_localizations.dart';

class SaicPortalAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SaicPortalAppBar({
    super.key,
    required this.title,
    this.fullName,
    this.onNotificationsPressed,
    this.unreadNotificationsCount = 0,
    this.onProfilePressed,
    this.extraActions = const <Widget>[],
  });

  final String title;
  final String? fullName;
  final VoidCallback? onNotificationsPressed;
  final int unreadNotificationsCount;
  final VoidCallback? onProfilePressed;
  final List<Widget> extraActions;

  String _initials(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return 'SC';
    final parts = trimmed
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Size get preferredSize => const Size.fromHeight(SaicLayout.dashboardHeader);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

    return AppBar(
      toolbarHeight: SaicLayout.dashboardHeader,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      systemOverlayStyle: SystemUiOverlayStyle.light,
      flexibleSpace: ValueListenableBuilder<double>(
        valueListenable: SaicScrollMotion.progress,
        builder: (context, progress, _) => CustomPaint(
          painter: SaicHeaderVectorPainter(
            progress: progress,
            dark: Theme.of(context).brightness == Brightness.dark,
            surfaceColor: Theme.of(context).colorScheme.surface,
          ),
          child: const SizedBox.expand(),
        ),
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (fullName != null && fullName!.isNotEmpty)
            Text(
              fullName!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Colors.white.withValues(alpha: .84)),
            ),
        ],
      ),
      actions: [
        ...extraActions,
        if (onNotificationsPressed != null)
          IconButton(
            tooltip: l10n.notificationsTooltip,
            onPressed: onNotificationsPressed,
            icon: Badge.count(
              count: unreadNotificationsCount,
              isLabelVisible: unreadNotificationsCount > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        if (onProfilePressed != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              tooltip: l10n.profileTabLabel,
              onPressed: onProfilePressed,
              icon: CircleAvatar(
                radius: 15,
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Text(
                  _initials(fullName),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class SaicPageAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SaicPageAppBar({
    super.key,
    required this.title,
    this.leading,
    this.actions = const <Widget>[],
    this.centerTitle = false,
    this.automaticallyImplyLeading = true,
  });

  final Widget title;
  final Widget? leading;
  final List<Widget> actions;
  final bool centerTitle;
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize => const Size.fromHeight(SaicLayout.compactHeader);

  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: SaicLayout.compactHeader,
    title: DefaultTextStyle.merge(
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      child: title,
    ),
    leading: leading,
    actions: actions,
    centerTitle: centerTitle,
    automaticallyImplyLeading: automaticallyImplyLeading,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
    ),
    systemOverlayStyle: SystemUiOverlayStyle.light,
    flexibleSpace: ValueListenableBuilder<double>(
      valueListenable: SaicScrollMotion.progress,
      builder: (context, progress, _) => CustomPaint(
        painter: SaicHeaderVectorPainter(
          compact: true,
          progress: progress,
          dark: Theme.of(context).brightness == Brightness.dark,
          surfaceColor: Theme.of(context).colorScheme.surface,
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

abstract final class SaicScrollMotion {
  static final ValueNotifier<double> progress = ValueNotifier<double>(0);

  static bool handle(ScrollNotification notification) {
    final context = notification.context;
    final disableMotion =
        context != null &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final next = disableMotion
        ? 0.0
        : (notification.metrics.pixels / 180).clamp(0.0, 1.0);
    if ((progress.value - next).abs() > .012) {
      progress.value = next;
    }
    return false;
  }
}

class SaicHeaderVectorPainter extends CustomPainter {
  const SaicHeaderVectorPainter({
    this.compact = false,
    this.progress = 0,
    this.dark = false,
    required this.surfaceColor,
  });

  final bool compact;
  final double progress;
  final bool dark;
  final Color surfaceColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = compact ? .68 : 1.0;
    final overlap = 30.0 + progress * 18;
    final vector = Paint()
      ..color = (dark ? SaicPalette.darkVector : SaicPalette.lightVector)
          .withValues(alpha: .44);
    final accent = Paint()..color = SaicPalette.brandOrange;
    final pale = Paint()..color = Colors.white.withValues(alpha: .08);
    canvas.save();
    canvas.translate(progress * 8, progress * -5);
    canvas.drawCircle(
      Offset(size.width * .83, size.height * .2),
      74 * scale,
      pale,
    );
    final path = Path()
      ..moveTo(size.width * .62, size.height)
      ..quadraticBezierTo(
        size.width * .74,
        size.height * .38,
        size.width,
        size.height * .55,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, vector);
    canvas.drawCircle(
      Offset(size.width * .94, size.height * .3),
      7 * scale,
      accent,
    );
    canvas.drawCircle(
      Offset(size.width * .73, size.height * .43),
      4 * scale,
      accent,
    );
    canvas.restore();

    final surface = Paint()..color = surfaceColor;
    final surfaceTop = size.height - overlap;
    final surfacePath = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, surfaceTop + 24)
      ..quadraticBezierTo(0, surfaceTop, 24, surfaceTop)
      ..lineTo(size.width - 24, surfaceTop)
      ..quadraticBezierTo(size.width, surfaceTop, size.width, surfaceTop + 24)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(surfacePath, surface);
  }

  @override
  bool shouldRepaint(covariant SaicHeaderVectorPainter oldDelegate) =>
      compact != oldDelegate.compact ||
      progress != oldDelegate.progress ||
      dark != oldDelegate.dark ||
      surfaceColor != oldDelegate.surfaceColor;
}

class SaicLayeredBody extends StatelessWidget {
  const SaicLayeredBody({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: SaicScrollMotion.progress,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        removeBottom: true,
        child: child,
      ),
      builder: (context, progress, body) {
        final overlap = 30.0 + progress * 18;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -overlap,
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                key: const ValueKey<String>('saic-layered-surface'),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                ),
              ),
            ),
            body!,
          ],
        );
      },
    );
  }
}
