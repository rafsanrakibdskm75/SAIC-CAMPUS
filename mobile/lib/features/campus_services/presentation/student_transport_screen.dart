import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_bloc.dart';
import '../application/campus_services_cubits.dart';
import '../data/campus_services_dtos.dart';
import '../data/campus_services_repository.dart';

class StudentTransportScreen extends StatefulWidget {
  const StudentTransportScreen({super.key});

  @override
  State<StudentTransportScreen> createState() => _StudentTransportScreenState();
}

class _StudentTransportScreenState extends State<StudentTransportScreen> {
  late final StudentTransportCubit _cubit;

  @override
  void initState() {
    super.initState();
    final repo = context.read<CampusServicesRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    _cubit = StudentTransportCubit(repository: repo, userId: userId);
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.servicesTransport)),
      body: SaicLayeredBody(
        child: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<
              StudentTransportCubit,
              AsyncDataState<StudentTransportResponseDto>
            >(
              bloc: _cubit,
              builder: (context, state) => switch (state) {
                AsyncSuccess<StudentTransportResponseDto>(data: final data) =>
                  _buildLoaded(context, l10n, data),
                AsyncFailure<StudentTransportResponseDto>(:final message) =>
                  ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: _cubit.load,
                      ),
                    ],
                  ),
                _ => ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: const [SaicShimmerSkeleton(itemCount: 3, itemHeight: 110)],
                ),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoaded(
    BuildContext context,
    AppLocalizations l10n,
    StudentTransportResponseDto data,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final assigned = data.assignment;

    return ListView(
      padding: const EdgeInsets.all(SaicSpacing.md),
      children: [
        if (data.isFromCache) ...[
          SaicOfflineBanner(
            message: l10n.offlineCachedBanner,
            retryLabel: l10n.retryButton,
            onRetry: _cubit.refresh,
          ),
          const SizedBox(height: SaicSpacing.sm),
        ],
        SaicSectionHeader(title: l10n.transportMyRoute),
        const SizedBox(height: SaicSpacing.xs),
        if (assigned == null)
          SaicEmptyState(
            icon: Icons.directions_bus_outlined,
            title: l10n.transportNoAssignmentTitle,
            description: l10n.transportNoAssignmentDesc,
          )
        else
          SaicStaggeredEntrance(
            index: 0,
            child: SaicSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const SaicIconBadge(
                        icon: Icons.directions_bus_filled_outlined,
                        tone: SaicTone.success,
                      ),
                      const SizedBox(width: SaicSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              assigned.routeName,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (assigned.pickupPointName != null)
                              Text(
                                '${assigned.pickupPointName}${assigned.pickupTime != null ? ' • ${assigned.pickupTime}' : ''}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: scheme.primary, fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: SaicSpacing.sm),
                  Wrap(
                    spacing: SaicSpacing.sm,
                    runSpacing: SaicSpacing.xs,
                    children: [
                      if (assigned.vehicleName != null)
                        SaicStatusChip(
                          label:
                              '${l10n.transportVehicle}: ${assigned.vehicleName}${assigned.registrationNumber != null ? ' (${assigned.registrationNumber})' : ''}',
                          tone: SaicTone.info,
                        ),
                      if (assigned.driverName != null)
                        SaicStatusChip(
                          label:
                              '${l10n.transportDriver}: ${assigned.driverName}${assigned.driverPhone != null ? ' · ${assigned.driverPhone}' : ''}',
                          tone: SaicTone.neutral,
                        ),
                      if (assigned.monthlyFee > 0)
                        SaicStatusChip(
                          label:
                              '${l10n.transportMonthlyFee}: ৳${assigned.monthlyFee.toStringAsFixed(0)}',
                          tone: SaicTone.warning,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: SaicSpacing.lg),
        SaicSectionHeader(title: l10n.transportAllRoutes),
        const SizedBox(height: SaicSpacing.xs),
        if (data.routes.isEmpty)
          SaicEmptyState(
            icon: Icons.route_outlined,
            title: l10n.transportNoRoutesTitle,
            description: l10n.transportNoRoutesDesc,
          )
        else
          for (var i = 0; i < data.routes.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
              child: SaicStaggeredEntrance(
                index: i + 1,
                child: SaicSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: SaicSpacing.md,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      SaicSpacing.md,
                      0,
                      SaicSpacing.md,
                      SaicSpacing.md,
                    ),
                    leading: const Icon(Icons.alt_route_rounded),
                    title: Text(
                      data.routes[i].name,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      [
                        if (data.routes[i].vehicleName != null)
                          data.routes[i].vehicleName!,
                        if (data.routes[i].monthlyFee > 0)
                          '৳${data.routes[i].monthlyFee.toStringAsFixed(0)}/mo',
                      ].join(' • '),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    children: [
                      if (data.routes[i].driverName != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.person_outline, size: 18),
                          title: Text(
                            '${l10n.transportDriver}: ${data.routes[i].driverName}',
                          ),
                          subtitle: data.routes[i].driverPhone != null
                              ? Text(data.routes[i].driverPhone!)
                              : null,
                        ),
                      if (data.routes[i].pickupPoints.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.transportPickupStops,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        for (final stop in data.routes[i].pickupPoints)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    stop.name,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                                if (stop.pickupTime != null)
                                  Text(
                                    stop.pickupTime!,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
