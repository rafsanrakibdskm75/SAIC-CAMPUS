import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_brand_logo.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_glass_widgets.dart';
import '../../../l10n/app_localizations.dart';

class StudentProfileDrawer extends StatelessWidget {
  const StudentProfileDrawer({
    super.key,
    required this.user,
    required this.onProfilePressed,
    required this.onDigitalIdPressed,
    required this.onSecurityPressed,
  });

  final UserSummaryDto user;
  final VoidCallback onProfilePressed;
  final VoidCallback onDigitalIdPressed;
  final VoidCallback onSecurityPressed;

  String get _initials {
    final words = user.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'SC';
    if (words.length == 1) return words.first[0].toUpperCase();
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  void _closeAndRun(BuildContext context, VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final id = user.uniqueId ?? user.studentIdNumber;
    final pageBg = isDark
        ? SaicSurfaceColors.darkPage
        : SaicSurfaceColors.lightPage;

    return Container(
      color: pageBg,
      child: SafeArea(
        top: false,
        child: ListView(
          primary: false,
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(
                SaicSpacing.md,
                MediaQuery.paddingOf(context).top + SaicSpacing.sm,
                SaicSpacing.sm,
                SaicSpacing.lg,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [
                          SaicPalette.darkHeader,
                          SaicPalette.skyDeep,
                        ]
                      : const [
                          SaicPalette.skyDeep,
                          SaicPalette.skyPrimary,
                          SaicPalette.skyLight,
                        ],
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SaicBrandLogo(size: 32, borderRadius: 9),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'SAIC CAMPUS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.cancelButton,
                        color: Colors.white,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: SaicSpacing.md),
                  Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.85),
                            width: 2,
                          ),
                        ),
                        child: (user.avatarUrl?.trim().isNotEmpty ?? false)
                            ? ClipOval(
                                child: Image.network(
                                  user.avatarUrl!.trim(),
                                  width: 56,
                                  height: 56,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Center(
                                    child: Text(
                                      _initials,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: SaicPalette.skyPrimary,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Center(
                                child: Text(
                                  _initials,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: SaicPalette.skyPrimary,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: SaicSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.md,
                SaicSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: SaicSpacing.xs,
                    runSpacing: SaicSpacing.xs,
                    children: [
                      SaicStatusChip(
                        label: l10n.verifiedBadge,
                        tone: SaicTone.success,
                        icon: Icons.check_circle_rounded,
                      ),
                      if (id != null && id.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? SaicSurfaceColors.darkContent
                                : Colors.white,
                            borderRadius: BorderRadius.circular(
                              SaicRadius.pill,
                            ),
                            border: Border.all(
                              color: isDark
                                  ? scheme.outlineVariant
                                  : SaicPalette.iceBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.badge_outlined,
                                size: 14,
                                color: SaicPalette.skyPrimary,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  '${l10n.studentIdLabel}: $id',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if ((user.departmentName ?? '').isNotEmpty) ...[
                    const SizedBox(height: SaicSpacing.xs),
                    Text(
                      user.departmentName!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Divider(
              height: 1,
              color: isDark ? scheme.outlineVariant : SaicPalette.iceBorder,
            ),
            const SizedBox(height: SaicSpacing.xs),
            SaicStaggeredEntrance(
              index: 0,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: SaicPastelIconTile.blue(
                    icon: Icons.person_outline_rounded,
                    size: 38,
                    iconSize: 20,
                  ),
                  title: Text(l10n.profileTabLabel),
                  subtitle: Text(l10n.accountSettingsTitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _closeAndRun(context, onProfilePressed),
                ),
              ),
            ),
            SaicStaggeredEntrance(
              index: 1,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: SaicPastelIconTile.blue(
                    icon: Icons.credit_card_outlined,
                    size: 38,
                    iconSize: 20,
                  ),
                  title: Text(l10n.digitalIdDrawerLabel),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _closeAndRun(context, onDigitalIdPressed),
                ),
              ),
            ),
            SaicStaggeredEntrance(
              index: 2,
              child: Material(
                color: Colors.transparent,
                child: ListTile(
                  leading: SaicPastelIconTile.blue(
                    icon: Icons.shield_outlined,
                    size: 38,
                    iconSize: 20,
                  ),
                  title: Text(l10n.securityDrawerLabel),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _closeAndRun(context, onSecurityPressed),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
