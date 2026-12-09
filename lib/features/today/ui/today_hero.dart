import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/animated_number.dart';
import '../../../core/widgets/animated_progress_bar.dart';
import '../providers/today_providers.dart';

/// Today's lilac hero block: the habit counts for today, the best current
/// streak, a progress bar and the last 7 days.
///
/// Lilac is the owner colour of Today, so the block is drawn in `habit` and
/// every mark inside it is `on-block`.
class TodayHeroCard extends StatelessWidget {
  const TodayHeroCard({
    required this.hero,
    this.today,
    this.onAddHabit,
    super.key,
  });

  /// The hero data. When [TodayHero.scheduled] is 0 the block shows the
  /// empty state instead of numbers.
  final TodayHero hero;

  /// Today's 'YYYY-MM-DD', used to mark the last strip cell.
  final String? today;

  /// Opens the new-habit form (empty state only).
  final VoidCallback? onAddHabit;

  /// Inner padding of the block.
  static const double padding = 18;

  /// Strip cell geometry.
  static const double cellHeight = 22;
  static const double cellRadius = 7;
  static const double todayBorder = 2;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Container(
      key: const Key('today-hero'),
      width: double.infinity,
      padding: const EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: colors.habit,
        borderRadius: BorderRadius.circular(radius.radiusLg),
      ),
      child: hero.scheduled == 0
          ? _EmptyHero(onAddHabit: onAddHabit)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Habits done',
                        style: text.label.copyWith(color: colors.onBlock),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (hero.bestStreak > 0) ...[
                      Icon(
                        LucideIcons.flame,
                        size: 16,
                        color: colors.onBlock,
                      ),
                      SizedBox(width: space.space1),
                      Text(
                        '${hero.bestStreak} day streak',
                        style: text.caption.copyWith(color: colors.onBlock),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: space.space3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: AnimatedNumber(
                          value: hero.done,
                          format: (v) => '${v.round()} of ${hero.scheduled}',
                          style: text.heroNumber.copyWith(
                            color: colors.onBlock,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                    SizedBox(width: space.space1),
                    Flexible(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: space.space1),
                        child: Text(
                          hero.caption,
                          style: text.caption.copyWith(color: colors.onBlock),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: space.space3),
                AnimatedProgressBar(
                  value: hero.done / hero.scheduled,
                  color: colors.onBlock,
                  trackColor: colors.blockTrack,
                  borderRadius: radius.radiusSm,
                ),
                SizedBox(height: space.space4),
                Row(
                  children: [
                    for (var i = 0; i < hero.days.length; i++) ...[
                      if (i > 0) SizedBox(width: space.space1),
                      Expanded(
                        child: _StripCell(
                          day: hero.days[i],
                          isToday: hero.days[i].day == today,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
    );
  }
}

/// One day of the strip: a coloured cell and its 2-letter weekday.
class _StripCell extends StatelessWidget {
  const _StripCell({required this.day, required this.isToday});

  final HeroDay day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    final fill = switch (day.state) {
      HeroDayState.done => colors.onBlock,
      HeroDayState.partial => colors.onBlock.withValues(alpha: 0.5),
      HeroDayState.none => colors.blockTrack,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          key: Key('hero-strip-${day.day}'),
          height: TodayHeroCard.cellHeight,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(
                    TodayHeroCard.cellRadius,
                  ),
                ),
              ),
              if (isToday)
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(
                      TodayHeroCard.cellRadius,
                    ),
                    border: Border.all(
                      color: colors.onBlock,
                      width: TodayHeroCard.todayBorder,
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: space.space1),
        Text(
          day.label,
          style: text.navLabel.copyWith(color: colors.onBlock),
          maxLines: 1,
          overflow: TextOverflow.clip,
        ),
      ],
    );
  }
}

/// The hero with no habits yet: one line and the add button.
class _EmptyHero extends StatelessWidget {
  const _EmptyHero({this.onAddHabit});

  final VoidCallback? onAddHabit;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'No habits yet',
          style: text.rowTitle.copyWith(color: colors.onBlock),
        ),
        SizedBox(height: space.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: Material(
            color: colors.onBlock,
            borderRadius: BorderRadius.circular(radius.radiusMd),
            child: InkWell(
              onTap: onAddHabit,
              borderRadius: BorderRadius.circular(radius.radiusMd),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: space.space4,
                  vertical: space.space2,
                ),
                child: Text(
                  'Add a habit',
                  style: text.label.copyWith(color: colors.habit),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
