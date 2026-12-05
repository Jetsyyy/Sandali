import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../core/theme.dart';

/// Shows "finished while closed" / "missed" notices at the top of a page.
class NoticesBanner extends ConsumerWidget {
  const NoticesBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(noticesProvider);
    if (notices.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final n in notices)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: SandaliColors.coral.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_paused_rounded, color: SandaliColors.coral),
                    const SizedBox(width: 10),
                    Expanded(child: Text(n, style: const TextStyle(fontWeight: FontWeight.w600))),
                    IconButton(
                      tooltip: 'Dismiss',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => ref.read(noticesProvider.notifier).dismiss(n),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Centers content and limits width on large screens.
class PageBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const PageBody({super.key, required this.child, this.maxWidth = 1100});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700))));
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'Still up? Magandang gabi';
  if (h < 12) return 'Magandang umaga';
  if (h < 18) return 'Magandang hapon';
  return 'Magandang gabi';
}
