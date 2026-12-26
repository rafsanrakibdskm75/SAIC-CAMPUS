import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/widgets/saic_app_bar.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../../core/widgets/saic_states.dart';
import '../data/blueprint_api.dart';

/// Simple page shell for blueprint screens, matching existing pages.
class BpScaffold extends StatelessWidget {
  const BpScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.floatingActionButton,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SaicPageAppBar(title: Text(title), actions: actions),
      floatingActionButton: floatingActionButton,
      body: SaicLayeredBody(child: SafeArea(top: false, child: child)),
    );
  }
}

/// Loads [loader] once, with pull-to-refresh, loading/error states.
class BpLoader<T> extends StatefulWidget {
  const BpLoader({super.key, required this.loader, required this.builder});

  final Future<T> Function(BlueprintApi api) loader;
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  @override
  State<BpLoader<T>> createState() => _BpLoaderState<T>();
}

class _BpLoaderState<T> extends State<BpLoader<T>> {
  late Future<T> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loader(context.read<BlueprintApi>());
  }

  Future<void> _reloadAsync() async {
    final next = widget.loader(context.read<BlueprintApi>());
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  void _reload() {
    setState(() {
      _future = widget.loader(context.read<BlueprintApi>());
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SaicLoadingView();
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(SaicSpacing.md),
            child: SaicErrorState(
              message: bpError(snapshot.error!),
              retryLabel: 'Retry',
              onRetry: _reload,
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _reloadAsync,
          child: widget.builder(context, snapshot.data as T, _reload),
        );
      },
    );
  }
}

class BpEmpty extends StatelessWidget {
  const BpEmpty({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(SaicSpacing.md),
      child: SaicEmptyState(
        icon: Icons.inbox_outlined,
        title: title,
        description: 'Nothing here yet.',
      ),
    );
  }
}

/// Generic record card: title, subtitle lines, optional trailing actions.
class BpRecordCard extends StatelessWidget {
  const BpRecordCard({
    super.key,
    required this.title,
    this.lines = const [],
    this.badge,
    this.actions = const [],
    this.onTap,
  });

  final String title;
  final List<String> lines;
  final String? badge;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: SaicSpacing.xs),
      child: SaicSurfaceCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (badge != null && badge!.isNotEmpty)
                  SaicStatusChip(label: badge!, tone: SaicTone.info),
              ],
            ),
            for (final line in lines.where((l) => l.trim().isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  line,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: SaicSpacing.xs),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}

class BpStatGrid extends StatelessWidget {
  const BpStatGrid({super.key, required this.stats});

  final List<({IconData icon, String label, String value})> stats;

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, constraints) {
        final useSingleColumn = constraints.maxWidth < 320 || textScale >= 1.65;
        final columns = useSingleColumn
            ? 1
            : (constraints.maxWidth >= 720 ? 4 : 2);
        final tileWidth =
            (constraints.maxWidth - (SaicSpacing.xs * (columns - 1))) / columns;
        return Wrap(
          spacing: SaicSpacing.xs,
          runSpacing: SaicSpacing.xs,
          children: [
            for (final stat in stats)
              SizedBox(
                width: tileWidth,
                child: SaicMetricTile(
                  icon: stat.icon,
                  label: stat.label,
                  value: stat.value,
                ),
              ),
          ],
        );
      },
    );
  }
}

void bpToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Text-field form dialog. Returns entered values keyed by field name,
/// or null when cancelled. Numeric fields are parsed by the caller.
Future<Map<String, String>?> bpFormDialog(
  BuildContext context, {
  required String title,
  required List<({String key, String label, bool number, bool obscure})> fields,
  String submitLabel = 'Save',
}) async {
  final controllers = {
    for (final field in fields) field.key: TextEditingController(),
  };
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final field in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: controllers[field.key],
                  obscureText: field.obscure,
                  keyboardType: field.number
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: field.label,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop({
            for (final entry in controllers.entries)
              entry.key: entry.value.text.trim(),
          }),
          child: Text(submitLabel),
        ),
      ],
    ),
  );
  for (final controller in controllers.values) {
    controller.dispose();
  }
  return result;
}

({String key, String label, bool number, bool obscure}) bpField(
  String key,
  String label, {
  bool number = false,
  bool obscure = false,
}) => (key: key, label: label, number: number, obscure: obscure);

double bpNum(String? value) => double.tryParse(value ?? '') ?? 0;
