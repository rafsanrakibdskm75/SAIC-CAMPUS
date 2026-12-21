import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/motion/saic_vector_scene.dart';
import '../../../core/network/dto/auth_dtos.dart';
import '../../../core/widgets/saic_cards.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final id = user.uniqueId ?? user.studentIdNumber;

    return SafeArea(
      top: false,
      child: ListView(
        primary: false,
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: MediaQuery.paddingOf(context).top + 56,
            child: SaicVectorCanopy(
              pose: SaicVectorPose.portalCompact,
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IconButton(
                      tooltip: l10n.cancelButton,
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: scheme.onPrimaryContainer,
                                        ),
                                  ),
                                ),
                              ),
                            )
                          : Text(
                              _initials,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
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
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SaicSpacing.md),
                SaicStatusChip(
                  label: l10n.verifiedBadge,
                  tone: SaicTone.success,
                  icon: Icons.verified_outlined,
                ),
                if (id != null && id.isNotEmpty) ...[
                  const SizedBox(height: SaicSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SaicSpacing.sm,
                      vertical: SaicSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(SaicRadius.pill),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.badge_outlined,
                          size: 16,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: SaicSpacing.xs),
                        Flexible(
                          child: Text(
                            '${l10n.studentIdLabel}: $id',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if ((user.departmentName ?? '').isNotEmpty) ...[
                  const SizedBox(height: SaicSpacing.xs),
                  Text(
                    user.departmentName!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          SaicStaggeredEntrance(
            index: 0,
            child: ListTile(
              leading: const SaicIconBadge(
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
          SaicStaggeredEntrance(
            index: 1,
            child: ListTile(
              leading: const SaicIconBadge(
                icon: Icons.credit_card_outlined,
                size: 38,
                iconSize: 20,
              ),
              title: Text(l10n.digitalIdDrawerLabel),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _closeAndRun(context, onDigitalIdPressed),
            ),
          ),
          SaicStaggeredEntrance(
            index: 2,
            child: ListTile(
              leading: const SaicIconBadge(
                icon: Icons.shield_outlined,
                size: 38,
                iconSize: 20,
              ),
              title: Text(l10n.securityDrawerLabel),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _closeAndRun(context, onSecurityPressed),
            ),
          ),
        ],
      ),
    );
  }
}
