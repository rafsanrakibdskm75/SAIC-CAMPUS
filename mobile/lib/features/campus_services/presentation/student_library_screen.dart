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

class StudentLibraryScreen extends StatefulWidget {
  const StudentLibraryScreen({super.key});

  @override
  State<StudentLibraryScreen> createState() => _StudentLibraryScreenState();
}

class _StudentLibraryScreenState extends State<StudentLibraryScreen> {
  late final StudentLibraryCubit _cubit;
  final _searchController = TextEditingController();
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    final repo = context.read<CampusServicesRepository>();
    final userId = context.read<AuthBloc>().state.user?.id ?? '';
    _cubit = StudentLibraryCubit(repository: repo, userId: userId);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: SaicPageAppBar(title: Text(l10n.servicesLibrary)),
      body: SaicLayeredBody(
        child: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: _cubit.refresh,
            child: BlocBuilder<StudentLibraryCubit, StudentLibraryState>(
              bloc: _cubit,
              builder: (context, state) => switch (state.data) {
                AsyncSuccess<StudentLibraryResponseDto>(data: final data) =>
                  _buildLoaded(context, l10n, data),
                AsyncFailure<StudentLibraryResponseDto>(:final message) =>
                  ListView(
                    padding: const EdgeInsets.all(SaicSpacing.md),
                    children: [
                      SaicErrorState(
                        message: message,
                        retryLabel: l10n.retryButton,
                        onRetry: () => _cubit.load(),
                      ),
                    ],
                  ),
                _ => ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: const [SaicShimmerSkeleton(itemCount: 4, itemHeight: 88)],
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
    StudentLibraryResponseDto data,
  ) {
    final scheme = Theme.of(context).colorScheme;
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
                      icon: Icons.menu_book_outlined,
                      label: l10n.libraryActiveLoans,
                      value: '${data.summary.activeLoans}',
                      subtitle:
                          '${data.summary.overdueCount} ${l10n.libraryOverdue}',
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: SaicMetricTile(
                      icon: Icons.assignment_return_outlined,
                      label: l10n.libraryReturned,
                      value: '${data.summary.returnedCount}',
                      subtitle:
                          '${l10n.libraryFines}: ৳${data.summary.totalFine.toStringAsFixed(0)}',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: SaicSpacing.md),
        SegmentedButton<int>(
          segments: [
            ButtonSegment<int>(
              value: 0,
              icon: const Icon(Icons.bookmark_outline),
              label: Text(l10n.libraryMyLoans),
            ),
            ButtonSegment<int>(
              value: 1,
              icon: const Icon(Icons.local_library_outlined),
              label: Text(l10n.libraryCatalog),
            ),
          ],
          selected: <int>{_tabIndex},
          onSelectionChanged: (sel) => setState(() => _tabIndex = sel.first),
        ),
        const SizedBox(height: SaicSpacing.md),
        if (_tabIndex == 0) ...[
          if (data.loans.isEmpty)
            SaicEmptyState(
              icon: Icons.menu_book_outlined,
              title: l10n.libraryNoLoansTitle,
              description: l10n.libraryNoLoansDesc,
            )
          else
            for (var i = 0; i < data.loans.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                child: SaicStaggeredEntrance(
                  index: i + 1,
                  child: SaicSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data.loans[i].title,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: SaicSpacing.xs),
                            SaicStatusChip(
                              label: data.loans[i].isOverdue
                                  ? l10n.libraryOverdue
                                  : data.loans[i].status,
                              tone: data.loans[i].isOverdue
                                  ? SaicTone.danger
                                  : (data.loans[i].status == 'RETURNED'
                                        ? SaicTone.success
                                        : SaicTone.info),
                            ),
                          ],
                        ),
                        if (data.loans[i].author != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            data.loans[i].author!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                        const SizedBox(height: SaicSpacing.xs),
                        Wrap(
                          spacing: SaicSpacing.sm,
                          runSpacing: 4,
                          children: [
                            Text(
                              '${l10n.feesDueDate}: ${data.loans[i].dueDate}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            if (data.loans[i].fineAmount > 0)
                              Text(
                                '${l10n.libraryFines}: ৳${data.loans[i].fineAmount.toStringAsFixed(0)}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: scheme.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ] else ...[
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (q) => _cubit.load(search: q),
            decoration: InputDecoration(
              hintText: l10n.librarySearchHint,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _cubit.load(search: '');
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: SaicSpacing.md),
          if (data.catalog.isEmpty)
            SaicEmptyState(
              icon: Icons.search_off_outlined,
              title: l10n.libraryNoCatalogTitle,
              description: l10n.libraryNoCatalogDesc,
            )
          else
            for (var i = 0; i < data.catalog.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: SaicSpacing.sm),
                child: SaicStaggeredEntrance(
                  index: i + 1,
                  child: SaicSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                data.catalog[i].title,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: SaicSpacing.xs),
                            SaicStatusChip(
                              label: l10n.libraryAvailableCopies(
                                data.catalog[i].availableCopies,
                                data.catalog[i].totalCopies,
                              ),
                              tone: data.catalog[i].availableCopies > 0
                                  ? SaicTone.success
                                  : SaicTone.warning,
                            ),
                          ],
                        ),
                        if (data.catalog[i].author != null ||
                            data.catalog[i].categoryName != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (data.catalog[i].author != null)
                                data.catalog[i].author!,
                              if (data.catalog[i].categoryName != null)
                                data.catalog[i].categoryName!,
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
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
