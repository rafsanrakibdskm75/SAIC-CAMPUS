import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/saic_tokens.dart';

/// Animated shimmer/pulse skeleton placeholder for list and card loading states.
class SaicSkeletonLoader extends StatefulWidget {
  const SaicSkeletonLoader({
    super.key,
    this.itemCount = 5,
    this.padding = const EdgeInsets.all(SaicSpacing.md),
    this.cardHeight = 96,
  });

  final int itemCount;
  final EdgeInsetsGeometry padding;
  final double cardHeight;

  @override
  State<SaicSkeletonLoader> createState() => _SaicSkeletonLoaderState();
}

class _SaicSkeletonLoaderState extends State<SaicSkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      itemCount: widget.itemCount,
      separatorBuilder: (_, _) => const SizedBox(height: SaicSpacing.sm),
      itemBuilder: (context, index) {
        final card = _SkeletonCard(
          height: widget.cardHeight,
          baseColor: scheme.surfaceContainerHighest,
          highlightColor: scheme.surfaceContainerHigh,
        );
        if (disableAnimations) {
          return card;
        }
        return FadeTransition(opacity: _opacity, child: card);
      },
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({
    required this.height,
    required this.baseColor,
    required this.highlightColor,
  });

  final double height;
  final Color baseColor;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(SaicSpacing.md),
      decoration: BoxDecoration(
        color: highlightColor,
        borderRadius: BorderRadius.circular(SaicRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 72,
                height: 16,
                decoration: BoxDecoration(
                  color: baseColor,
                  borderRadius: BorderRadius.circular(SaicRadius.sm),
                ),
              ),
              const SizedBox(width: SaicSpacing.xs),
              Container(
                width: 56,
                height: 16,
                decoration: BoxDecoration(
                  color: baseColor,
                  borderRadius: BorderRadius.circular(SaicRadius.sm),
                ),
              ),
            ],
          ),
          const SizedBox(height: SaicSpacing.sm),
          Container(
            width: double.infinity,
            height: 14,
            decoration: BoxDecoration(
              color: baseColor,
              borderRadius: BorderRadius.circular(SaicRadius.sm),
            ),
          ),
          const SizedBox(height: SaicSpacing.xs),
          FractionallySizedBox(
            widthFactor: 0.65,
            child: Container(
              height: 12,
              decoration: BoxDecoration(
                color: baseColor,
                borderRadius: BorderRadius.circular(SaicRadius.sm),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Virtualized, incremental lazy-loading list built on [ListView.builder].
///
/// Renders [headerWidgets] above [items] inside the same lazy scroll view,
/// revealing items in chunks of [pageSize] as the user scrolls near the bottom
/// (and optionally triggering [onLoadMore] for server-side pagination).
class SaicLazyListView<T> extends StatefulWidget {
  const SaicLazyListView({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.headerWidgets = const <Widget>[],
    this.emptyWidget,
    this.pageSize = 15,
    this.loadMoreThresholdPx = 240,
    this.padding = const EdgeInsets.all(SaicSpacing.md),
    this.itemSpacing = SaicSpacing.sm,
    this.onLoadMore,
    this.hasMoreRemote = false,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final List<Widget> headerWidgets;
  final Widget? emptyWidget;
  final int pageSize;
  final double loadMoreThresholdPx;
  final EdgeInsetsGeometry padding;
  final double itemSpacing;
  final Future<void> Function()? onLoadMore;
  final bool hasMoreRemote;

  @override
  State<SaicLazyListView<T>> createState() => _SaicLazyListViewState<T>();
}

class _SaicLazyListViewState<T> extends State<SaicLazyListView<T>> {
  late final ScrollController _scrollController;
  late int _visibleCount;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _visibleCount = math.min(widget.pageSize, widget.items.length);
    _scrollController = ScrollController()..addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant SaicLazyListView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.items.length != oldWidget.items.length) {
      if (widget.items.length < _visibleCount) {
        _visibleCount = math.min(widget.pageSize, widget.items.length);
      } else if (_visibleCount == 0 && widget.items.isNotEmpty) {
        _visibleCount = math.min(widget.pageSize, widget.items.length);
      }
    }
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  bool get _hasMoreLocal => _visibleCount < widget.items.length;

  bool get _hasMore => _hasMoreLocal || widget.hasMoreRemote;

  void _handleScroll() {
    if (!_scrollController.hasClients || _isLoadingMore || !_hasMore) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels >=
        position.maxScrollExtent - widget.loadMoreThresholdPx) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingMore) return;
    setState(() => _isLoadingMore = true);
    try {
      if (_hasMoreLocal) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (!mounted) return;
        setState(() {
          _visibleCount = math.min(
            _visibleCount + widget.pageSize,
            widget.items.length,
          );
        });
      } else if (widget.hasMoreRemote && widget.onLoadMore != null) {
        await widget.onLoadMore!();
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerCount = widget.headerWidgets.length;
    final visibleItemCount = math.min(_visibleCount, widget.items.length);
    final showEmpty = visibleItemCount == 0 && widget.emptyWidget != null;
    final showFooter = !showEmpty && _hasMore;

    final totalCount =
        headerCount +
        (showEmpty ? 1 : visibleItemCount) +
        (showFooter ? 1 : 0);

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: widget.padding,
      scrollCacheExtent: const ScrollCacheExtent.pixels(360),
      itemCount: totalCount,
      itemBuilder: (context, index) {
        if (index < headerCount) {
          return widget.headerWidgets[index];
        }
        final bodyIndex = index - headerCount;
        if (showEmpty) {
          return widget.emptyWidget!;
        }
        if (bodyIndex < visibleItemCount) {
          return Padding(
            padding: EdgeInsets.only(bottom: widget.itemSpacing),
            child: widget.itemBuilder(
              context,
              widget.items[bodyIndex],
              bodyIndex,
            ),
          );
        }
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: SaicSpacing.md),
          child: Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ),
        );
      },
    );
  }
}
