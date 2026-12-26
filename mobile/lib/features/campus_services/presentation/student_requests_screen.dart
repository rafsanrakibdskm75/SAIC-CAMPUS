import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/bloc/async_data_cubit.dart';
import '../../../core/motion/saic_motion_widgets.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_dialogs.dart';
import '../../../core/widgets/saic_states.dart';
import '../../../l10n/app_localizations.dart';
import '../../authentication/application/auth_bloc.dart';
import '../application/campus_services_cubits.dart';
import '../data/campus_services_dtos.dart';
import '../data/campus_services_repository.dart';

SaicTone _requestTone(String status) {
  return switch (status.toUpperCase()) {
    'APPROVED' => SaicTone.success,
    'REJECTED' => SaicTone.danger,
    _ => SaicTone.warning,
  };
}

String _isoDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

class StudentRequestsScreen extends StatefulWidget {
  const StudentRequestsScreen({super.key});

  @override
  State<StudentRequestsScreen> createState() => _StudentRequestsScreenState();
}

class _StudentRequestsScreenState extends State<StudentRequestsScreen> {
  late final StudentRequestsCubit _cubit;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    final repo = context.read<CampusServicesRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    _cubit = StudentRequestsCubit(repository: repo, userId: userId);
  }

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _openNewLeaveSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewLeaveSheet(cubit: _cubit),
    );
  }

  Future<void> _confirmCancelLeave(StudentLeaveRequestDto req) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showSaicConfirmDialog(
      context,
      title: l10n.requestsCancelLeave,
      message: l10n.requestsCancelConfirm,
      cancelLabel: l10n.cancelButton,
      confirmLabel: l10n.requestsCancelLeave,
    );
    if (!confirmed || !mounted) return;
    await _cubit.cancelLeave(req.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.servicesRequests)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openNewLeaveSheet,
        icon: const Icon(Icons.add),
        label: Text(l10n.requestsNewLeave),
      ),
      body: SaicLayeredBody(
        child: SafeArea(
          top: false,
          child: BlocListener<StudentRequestsCubit, StudentRequestsState>(
            bloc: _cubit,
            listenWhen: (prev, curr) =>
                prev.actionSuccess != curr.actionSuccess ||
                prev.actionError != curr.actionError,
            listener: (context, state) {
              final msg = state.actionSuccess ?? state.actionError;
              if (msg != null && msg.isNotEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(msg)),
                );
              }
            },
            child: RefreshIndicator(
              onRefresh: _cubit.refresh,
              child: BlocBuilder<StudentRequestsCubit, StudentRequestsState>(
                bloc: _cubit,
                builder: (context, state) => switch (state.data) {
                  AsyncSuccess<StudentRequestsResponseDto>(data: final data) =>
                    _buildLoaded(context, l10n, state, data),
                  AsyncFailure<StudentRequestsResponseDto>(:final message) =>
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
                    children: const [SaicShimmerSkeleton(itemCount: 3, itemHeight: 96)],
                  ),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLoaded(
    BuildContext context,
    AppLocalizations l10n,
    StudentRequestsState state,
    StudentRequestsResponseDto data,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        SaicSpacing.md,
        SaicSpacing.md,
        SaicSpacing.md,
        96,
      ),
      children: [
        if (data.isFromCache) ...[
          SaicOfflineBanner(
            message: l10n.offlineCachedBanner,
            retryLabel: l10n.retryButton,
            onRetry: _cubit.refresh,
          ),
          const SizedBox(height: SaicSpacing.sm),
        ],
        SegmentedButton<int>(
          segments: [
            ButtonSegment<int>(
              value: 0,
              icon: const Icon(Icons.event_busy_outlined),
              label: Text(l10n.requestsLeaveTab),
            ),
            ButtonSegment<int>(
              value: 1,
              icon: const Icon(Icons.rule_outlined),
              label: Text(l10n.requestsCorrectionsTab),
            ),
          ],
          selected: <int>{_tabIndex},
          onSelectionChanged: (sel) => setState(() => _tabIndex = sel.first),
        ),
        const SizedBox(height: SaicSpacing.md),
        if (_tabIndex == 0) ...[
          if (data.leaveRequests.isEmpty)
            SaicEmptyState(
              icon: Icons.event_note_outlined,
              title: l10n.requestsNoLeavesTitle,
              description: l10n.requestsNoLeavesDesc,
              actionLabel: l10n.requestsNewLeave,
              onAction: _openNewLeaveSheet,
            )
          else
            for (var i = 0; i < data.leaveRequests.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                child: SaicStaggeredEntrance(
                  index: i,
                  child: SaicSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${data.leaveRequests[i].leaveType} · ${data.leaveRequests[i].fromDate} → ${data.leaveRequests[i].toDate}',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: SaicSpacing.xs),
                            SaicStatusChip(
                              label: data.leaveRequests[i].status,
                              tone: _requestTone(data.leaveRequests[i].status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          data.leaveRequests[i].reason,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (data.leaveRequests[i].reviewNote != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${l10n.requestsReviewNote}: ${data.leaveRequests[i].reviewNote}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                        if (data.leaveRequests[i].status == 'PENDING') ...[
                          const SizedBox(height: SaicSpacing.xs),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed:
                                  state.cancellingId == data.leaveRequests[i].id
                                  ? null
                                  : () => _confirmCancelLeave(
                                      data.leaveRequests[i],
                                    ),
                              icon: const Icon(Icons.close, size: 16),
                              label: Text(l10n.requestsCancelLeave),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        ] else ...[
          if (data.attendanceCorrections.isEmpty)
            SaicEmptyState(
              icon: Icons.fact_check_outlined,
              title: l10n.requestsNoCorrectionsTitle,
              description: l10n.requestsNoCorrectionsDesc,
            )
          else
            for (var i = 0; i < data.attendanceCorrections.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                child: SaicStaggeredEntrance(
                  index: i,
                  child: SaicSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${data.attendanceCorrections[i].subjectCode} — ${data.attendanceCorrections[i].subjectName}',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            SaicStatusChip(
                              label: data.attendanceCorrections[i].status,
                              tone: _requestTone(
                                data.attendanceCorrections[i].status,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${data.attendanceCorrections[i].sessionDate} • ${data.attendanceCorrections[i].oldStatus} → ${data.attendanceCorrections[i].newStatus}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        if (data.attendanceCorrections[i].reason != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            data.attendanceCorrections[i].reason!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ],
    );
  }
}

class _NewLeaveSheet extends StatefulWidget {
  const _NewLeaveSheet({required this.cubit});

  final StudentRequestsCubit cubit;

  @override
  State<_NewLeaveSheet> createState() => _NewLeaveSheetState();
}

class _NewLeaveSheetState extends State<_NewLeaveSheet> {
  final _reasonCtrl = TextEditingController();
  String _leaveType = 'SICK';
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();
  String? _formError;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        SaicSpacing.md,
        SaicSpacing.sm,
        SaicSpacing.md,
        MediaQuery.viewInsetsOf(context).bottom + SaicSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.requestsNewLeave,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: SaicSpacing.md),
            DropdownButtonFormField<String>(
              initialValue: _leaveType,
              decoration: InputDecoration(labelText: l10n.requestsLeaveType),
              items: const [
                DropdownMenuItem(value: 'SICK', child: Text('Sick')),
                DropdownMenuItem(value: 'CASUAL', child: Text('Casual')),
                DropdownMenuItem(value: 'EMERGENCY', child: Text('Emergency')),
                DropdownMenuItem(value: 'ACADEMIC', child: Text('Academic')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _leaveType = v);
              },
            ),
            const SizedBox(height: SaicSpacing.sm),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _fromDate,
                  firstDate: DateTime.now().subtract(const Duration(days: 7)),
                  lastDate: DateTime.now().add(const Duration(days: 180)),
                );
                if (picked != null && mounted) {
                  setState(() {
                    _fromDate = picked;
                    if (_toDate.isBefore(_fromDate)) {
                      _toDate = _fromDate;
                    }
                  });
                }
              },
              icon: const Icon(Icons.calendar_today, size: 16),
              label: Text('${l10n.requestsFromDate}: ${_isoDate(_fromDate)}'),
            ),
            const SizedBox(height: SaicSpacing.xs),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _toDate,
                  firstDate: _fromDate,
                  lastDate: DateTime.now().add(const Duration(days: 180)),
                );
                if (picked != null && mounted) {
                  setState(() => _toDate = picked);
                }
              },
              icon: const Icon(Icons.event, size: 16),
              label: Text('${l10n.requestsToDate}: ${_isoDate(_toDate)}'),
            ),
            const SizedBox(height: SaicSpacing.sm),
            TextField(
              controller: _reasonCtrl,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: l10n.requestsReason,
                hintText: l10n.requestsReasonHint,
              ),
            ),
            if (_formError != null) ...[
              const SizedBox(height: SaicSpacing.xs),
              Text(
                _formError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: SaicSpacing.sm),
            BlocBuilder<StudentRequestsCubit, StudentRequestsState>(
              bloc: widget.cubit,
              builder: (_, st) => FilledButton(
                onPressed: st.isSubmitting
                    ? null
                    : () async {
                        final reason = _reasonCtrl.text.trim();
                        if (reason.isEmpty) {
                          setState(() => _formError = l10n.requestsReasonHint);
                          return;
                        }
                        final ok = await widget.cubit.submitLeave(
                          leaveType: _leaveType,
                          fromDate: _isoDate(_fromDate),
                          toDate: _isoDate(_toDate),
                          reason: reason,
                        );
                        if (!context.mounted) return;
                        if (ok) {
                          Navigator.of(context).pop();
                        } else {
                          setState(() => _formError = widget.cubit.state.actionError);
                        }
                      },
                child: Text(l10n.requestsSubmit),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
