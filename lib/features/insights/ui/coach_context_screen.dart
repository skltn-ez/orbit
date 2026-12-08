import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../providers/insights_providers.dart';

/// Read-only preview of the exact plain-text block the Coach would receive.
///
/// This is the trust contract for Phase 6: numbers, habit names, category
/// names and plan item names only — never a transaction note, a food name or
/// a habit note.
class CoachContextScreen extends ConsumerWidget {
  const CoachContextScreen({super.key, this.period});

  /// When set (the Coach chat passes its own period), the preview shows
  /// that period's context instead of the Insights tab's selected one.
  final InsightsPeriod? period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final period = this.period;
    final contextText = period == null
        ? ref.watch(coachContextProvider)
        : ref.watch(coachContextForPeriodProvider(period));

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            Row(
              children: [
                IconButton(
                  key: const Key('coach-context-back'),
                  icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Text(
                    'What Coach sees',
                    style: text.screenTitle.copyWith(color: colors.ink),
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space2),
            Text(
              'Exactly the text a coach would receive. Numbers, habit names, '
              'category names and plan names only — never a note.',
              style: text.body.copyWith(color: colors.muted),
            ),
            SizedBox(height: space.space4),
            OrbitCard(
              child: contextText == null
                  ? const Center(child: CircularProgressIndicator())
                  : SelectableText(
                      contextText,
                      key: const Key('coach-context-text'),
                      style: text.caption.copyWith(
                        color: colors.ink,
                        fontFamily: 'monospace',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
