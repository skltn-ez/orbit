import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/grouped_int.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../appearance/providers/appearance_providers.dart';
import '../../backup/providers/backup_providers.dart';
import '../../coach/providers/coach_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../fuel/ui/kcal_target_sheet.dart';
import '../../habits/providers/habit_providers.dart';
import '../../wallet/providers/wallet_providers.dart';
import 'about_section.dart';
import 'backup_sheet.dart';

const double _groupLabelSpacing = 1.2;

/// Settings — reached from the gear on the Today tab only.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;

    final profile = ref.watch(profileProvider).value;
    final kcalTarget = profile?.kcalTarget;
    final archivedCount = ref
        .watch(allHabitsProvider)
        .value
        ?.where((habit) => habit.archivedAt != null)
        .length;
    final themeName = ref.watch(appearanceProvider).value?.palette.name;
    final month = ref.watch(currentMonthProvider);
    final walletBudget = ref
        .watch(walletMonthProvider(month))
        .value
        ?.overallBudgetPaisa;
    final keyState = ref.watch(coachApiKeyProvider);
    final lastBackupMs = ref.watch(lastBackupProvider).value;

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            space.space5,
            space.space6 + space.space4,
            space.space5,
            space.space6 * 2,
          ),
          children: [
            _SettingsHeader(onBack: () => context.pop()),
            SizedBox(height: space.space4 + space.space1 * 0.5),
            const AboutSection(),
            _SettingsGroup(
              title: 'App',
              rows: [
                _SettingsRow(
                  icon: LucideIcons.palette,
                  title: 'Appearance',
                  subtitle: 'Theme, accent and corners',
                  trailing: themeName,
                  onTap: () => context.push('/settings/appearance'),
                ),
                _SettingsRow(
                  icon: LucideIcons.slidersHorizontal,
                  title: 'Preferences',
                  subtitle: 'Week, Today layout and feedback',
                  onTap: () => context.push('/settings/preferences'),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'Areas',
              rows: [
                _SettingsRow(
                  icon: LucideIcons.flame,
                  title: 'Habits',
                  subtitle: 'Archived and paused habits',
                  trailing: archivedCount == null
                      ? null
                      : '$archivedCount archived',
                  onTap: () => context.push('/habits/manage'),
                ),
                _SettingsRow(
                  icon: LucideIcons.calendar,
                  title: 'Plan',
                  subtitle: 'Semester and archived items',
                  onTap: () => context.push('/plan/manage'),
                ),
                _SettingsRow(
                  icon: LucideIcons.fuel,
                  title: 'Fuel',
                  subtitle: 'Calorie target',
                  trailing: kcalTarget == null
                      ? 'Not set'
                      : '${formatGroupedInt(kcalTarget)} kcal',
                  onTap: () => KcalTargetSheet.show(context),
                ),
                _SettingsRow(
                  icon: LucideIcons.wallet,
                  title: 'Wallet',
                  subtitle: 'Budget and categories',
                  trailing: walletBudget == null
                      ? null
                      : formatPaisa(walletBudget),
                  onTap: () => context.push('/wallet/manage'),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'Coach',
              rows: [
                _SettingsRow(
                  icon: LucideIcons.messageSquare,
                  title: 'Coach',
                  subtitle: 'OpenRouter key and model',
                  trailing: keyState.hasValue
                      ? (keyState.value != null ? 'Key set' : 'No key')
                      : null,
                  onTap: () => context.push('/settings/coach'),
                ),
                _SettingsRow(
                  icon: LucideIcons.eyeOff,
                  title: 'What Coach sees',
                  subtitle: 'The exact numbers that leave the phone',
                  onTap: () => context.push('/insights/coach-context'),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'Data',
              rows: [
                _SettingsRow(
                  icon: LucideIcons.database,
                  title: 'Backup and restore',
                  subtitle: _lastBackupSubtitle(ref, lastBackupMs),
                  onTap: () => BackupSheet.show(context),
                ),
                _SettingsRow(
                  icon: LucideIcons.info,
                  title: 'About',
                  subtitle: 'Updates, licences and privacy',
                  onTap: () => context.push('/about'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "Never" or "Last backup today/yesterday/N days ago" in Kathmandu days.
  String _lastBackupSubtitle(WidgetRef ref, int? utcMs) {
    if (utcMs == null) return 'Never';
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final backupDay = KathmanduDay.fromDayKey(KathmanduDay.dayKey(instant));
    final today = KathmanduDay.fromDayKey(
      KathmanduDay.dayKey(ref.read(clockProvider)()),
    );
    if (backupDay == null || today == null) return 'Last backup recently';
    final days = today.difference(backupDay).inDays;
    if (days <= 0) return 'Last backup today';
    if (days == 1) return 'Last backup yesterday';
    return 'Last backup $days days ago';
  }
}

class _SettingsHeader extends StatelessWidget {
  const _SettingsHeader({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;

    return Row(
      children: [
        IconButton(
          key: const Key('settings-back'),
          padding: EdgeInsets.zero,
          iconSize: OrbitSizes.iconLarge,
          icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
          onPressed: onBack,
        ),
        SizedBox(width: space.space1),
        Expanded(
          child: Text(
            'Settings',
            style: text.pageTitle.copyWith(color: colors.ink),
          ),
        ),
      ],
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.rows});

  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            space.space1,
            space.space5,
            space.space1,
            space.space2,
          ),
          child: Text(
            title.toUpperCase(),
            style: text.small.copyWith(
              color: colors.text3,
              letterSpacing: _groupLabelSpacing,
            ),
          ),
        ),
        OrbitCard(
          padding: EdgeInsets.zero,
          borderRadius: radius.hero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Container(
                    height: OrbitSizes.hairline,
                    color: colors.line,
                  ),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final value = trailing;
    final inset = space.space3 + space.space1;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: inset),
        child: Row(
          children: [
            Container(
              width: OrbitSizes.controlCompact,
              height: OrbitSizes.controlCompact,
              decoration: ShapeDecoration(
                color: colors.surface2,
                shape: orbitShape(radius.chip),
              ),
              child: Icon(
                icon,
                size: OrbitSizes.iconMedium,
                color: colors.ink,
              ),
            ),
            SizedBox(width: space.space2 + space.space1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.rowTitle.copyWith(color: colors.ink),
                  ),
                  SizedBox(height: space.space1 * 0.5),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.caption.copyWith(color: colors.text2),
                  ),
                ],
              ),
            ),
            if (value != null) ...[
              SizedBox(width: space.space2),
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.label.copyWith(color: colors.text2),
                ),
              ),
            ],
            SizedBox(width: space.space2),
            Icon(
              LucideIcons.chevronRight,
              size: OrbitSizes.iconSmall,
              color: colors.text3,
            ),
          ],
        ),
      ),
    );
  }
}
