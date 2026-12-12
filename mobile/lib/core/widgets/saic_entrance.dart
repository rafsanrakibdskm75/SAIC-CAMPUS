import 'package:material_ui/material_ui.dart';

import '../motion/saic_motion_widgets.dart';

/// Adds a short entrance to important dashboard content, respecting the
/// platform's reduced-motion preference.
class SaicEntrance extends StatelessWidget {
  const SaicEntrance({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    return SaicStaggeredEntrance(index: index, child: child);
  }
}
