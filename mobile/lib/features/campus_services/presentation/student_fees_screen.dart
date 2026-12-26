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

enum _FeeFilter { all, unpaid, paid }

String _formatBdt(double amount) {
  final rounded = amount.toStringAsFixed(amount.truncateToDouble() == amount ? 0 : 2);
  return '৳$rounded';
}

SaicTone _invoiceTone(String status) {
  return switch (status.toUpperCase()) {
    'PAID' => SaicTone.success,
    'PARTIAL' => SaicTone.warning,
    'CANCELLED' => SaicTone.neutral,
    _ => SaicTone.danger,
  };
}

class StudentFeesScreen extends StatefulWidget {
  const StudentFeesScreen({super.key});

  @override
  State<StudentFeesScreen> createState() => _StudentFeesScreenState();
}

class _StudentFeesScreenState extends State<StudentFeesScreen> {
  late final StudentFeesCubit _cubit;
  _FeeFilter _filter = _FeeFilter.all;

  @override
  void initState() {
    super.initState();
    final repo = context.read<CampusServicesRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    _cubit = StudentFeesCubit(repository: repo, userId: userId);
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
      appBar: SaicPageAppBar(title: Text(l10n.servicesFees)),
      body: SaicLayeredBody(
        child: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<StudentFeesCubit, AsyncDataState<StudentFeesResponseDto>>(
              bloc: _cubit,
              builder: (context, state) => switch (state) {
                AsyncSuccess<StudentFeesResponseDto>(data: final data) =>
                  _buildLoaded(context, l10n, data),
                AsyncFailure<StudentFeesResponseDto>(:final message) =>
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
                  children: const [SaicShimmerSkeleton(itemCount: 4, itemHeight: 92)],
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
    StudentFeesResponseDto data,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final filtered = data.invoices.where((inv) {
      return switch (_filter) {
        _FeeFilter.all => true,
        _FeeFilter.unpaid => inv.dueAmount > 0.009 && inv.status != 'CANCELLED',
        _FeeFilter.paid => inv.status == 'PAID',
      };
    }).toList();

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
        SaicStaggeredEntrance(
          index: 0,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final columns = constraints.maxWidth < 320 || textScale >= 1.65 ? 1 : 2;
              final width =
                  (constraints.maxWidth - SaicSpacing.xs * (columns - 1)) / columns;
              return Wrap(
                spacing: SaicSpacing.xs,
                runSpacing: SaicSpacing.xs,
                children: [
                  SizedBox(
                    width: width,
                    child: SaicMetricTile(
                      icon: Icons.account_balance_wallet_outlined,
                      label: l10n.feesTotalDue,
                      value: _formatBdt(data.summary.totalDue),
                      subtitle: '${data.summary.unpaidCount} ${l10n.feesUnpaidInvoices}',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: SaicMetricTile(
                      icon: Icons.check_circle_outline,
                      label: l10n.feesTotalPaid,
                      value: _formatBdt(data.summary.totalPaid),
                      subtitle:
                          '${l10n.feesTotalBilled}: ${_formatBdt(data.summary.totalBilled)}',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: SaicSpacing.md),
        Wrap(
          spacing: SaicSpacing.xs,
          runSpacing: SaicSpacing.xs,
          children: [
            ChoiceChip(
              label: Text(l10n.feesFilterAll),
              selected: _filter == _FeeFilter.all,
              onSelected: (_) => setState(() => _filter = _FeeFilter.all),
            ),
            ChoiceChip(
              label: Text(l10n.feesFilterUnpaid),
              selected: _filter == _FeeFilter.unpaid,
              onSelected: (_) => setState(() => _filter = _FeeFilter.unpaid),
            ),
            ChoiceChip(
              label: Text(l10n.feesFilterPaid),
              selected: _filter == _FeeFilter.paid,
              onSelected: (_) => setState(() => _filter = _FeeFilter.paid),
            ),
          ],
        ),
        const SizedBox(height: SaicSpacing.md),
        if (filtered.isEmpty)
          SaicEmptyState(
            icon: Icons.receipt_long_outlined,
            title: l10n.feesNoInvoicesTitle,
            description: l10n.feesNoInvoicesDesc,
          )
        else
          for (var i = 0; i < filtered.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
              child: SaicStaggeredEntrance(
                index: i + 1,
                child: SaicSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: SaicSpacing.md,
                      vertical: SaicSpacing.xxs,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(
                      SaicSpacing.md,
                      0,
                      SaicSpacing.md,
                      SaicSpacing.md,
                    ),
                    title: Wrap(
                      spacing: SaicSpacing.xs,
                      runSpacing: SaicSpacing.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          filtered[i].title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        SaicStatusChip(
                          label: filtered[i].status,
                          tone: _invoiceTone(filtered[i].status),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        spacing: SaicSpacing.sm,
                        runSpacing: 2,
                        children: [
                          Text(
                            filtered[i].invoiceNumber,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          Text(
                            '${l10n.feesTotalDue}: ${_formatBdt(filtered[i].dueAmount)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (filtered[i].dueDate != null)
                            Text(
                              '${l10n.feesDueDate}: ${filtered[i].dueDate}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                    children: [
                      const Divider(),
                      if (filtered[i].items.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.feesLineItems,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        for (final item in filtered[i].items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.description,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                                Text(
                                  _formatBdt(item.amount),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (filtered[i].payments.isNotEmpty) ...[
                        const SizedBox(height: SaicSpacing.sm),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.feesPayments,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: SaicSpacing.xs),
                        for (final pay in filtered[i].payments)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${pay.receiptNumber} · ${pay.method}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                                Text(
                                  _formatBdt(pay.amount),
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
