import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/db/app_database.dart';
import '../../../core/money/paisa.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/kathmandu_day.dart';
import '../../../core/utils/grouped_int.dart';
import '../../../core/widgets/settings_row.dart';
import '../../appearance/providers/appearance_providers.dart';
import '../../backup/providers/backup_providers.dart';
import '../../coach/providers/coach_providers.dart';
import '../../fuel/providers/fuel_providers.dart';
import '../../fuel/ui/kcal_target_sheet.dart';
import '../../habits/engine/habit_engine.dart';
import '../../habits/providers/habit_providers.dart';
import '../../plan/providers/plan_providers.dart';
import '../../wallet/providers/wallet_providers.dart';
import 'about_section.dart';
import 'backup_sheet.dart';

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
    final today = KathmanduDay.dayKey(ref.watch(clockProvider)());
    final habits = ref.watch(allHabitsProvider).value;
    final pausedCount = habits
        ?.where(
          (habit) =>
              habit.archivedAt == null &&
              isPausedDay(
                HabitInfo(
                  id: habit.id,
                  kind: habit.kind,
                  target: habit.target,
                  scheduleMask: habit.scheduleMask,
                  createdAtMs: habit.createdAt,
                  pausedFrom: habit.pausedFrom,
                  pausedUntil: habit.pausedUntil,
                ),
                today,
              ),
        )
        .length;
    final themeName = ref.watch(appearanceProvider).value?.palette.name;
    final planItems = ref.watch(planItemsProvider).value;
    final semesterName = _currentSemesterLabel(planItems, today);
    final month = ref.watch(currentMonthProvider);
    final walletBudget = ref
        .watch(walletMonthProvider(month))
        .value
        ?.overallBudgetPaisa;
    final keyState = ref.watch(coachApiKeyProvider);
    final lastBackupMs = ref.watch(lastBackupProvider).value;
    final (backupValue, backupOverdue) = _backupStatus(
      lastBackupMs,
      ref.watch(clockProvider)(),
    );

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
            SettingsRowGroup(
              title: 'App',
              rows: [
                SettingsRow(
                  icon: LucideIcons.palette,
                  title: 'Appearance',
                  subtitle: 'Theme, accent and corners',
                  trailingValue: themeName,
                  key: const Key('settings-row-appearance'),
                  onTap: () => context.push('/settings/appearance'),
                ),
                SettingsRow(
                  icon: LucideIcons.slidersHorizontal,
                  title: 'Preferences',
                  subtitle: 'Week, Today layout and feedback',
                  key: const Key('settings-row-preferences'),
                  onTap: () => context.push('/settings/preferences'),
                ),
              ],
            ),
            SettingsRowGroup(
              title: 'Areas',
              rows: [
                SettingsRow(
                  icon: LucideIcons.flame,
                  title: 'Habits',
                  subtitle: 'Archived and paused habits',
                  trailingValue:
                      archivedCount == null ||
                          pausedCount == null ||
                          (archivedCount == 0 && pausedCount == 0)
                      ? null
                      : '$archivedCount archived · $pausedCount paused',
                  key: const Key('settings-row-habits'),
                  onTap: () => context.push('/habits/manage'),
                ),
                SettingsRow(
                  icon: LucideIcons.calendar,
                  title: 'Plan',
                  subtitle: 'Semester and archived items',
                  trailingValue: semesterName,
                  key: const Key('settings-row-plan'),
                  onTap: () => context.push('/plan/manage'),
                ),
                SettingsRow(
                  icon: LucideIcons.fuel,
                  title: 'Fuel',
                  subtitle: 'Calorie target',
                  trailingValue: kcalTarget == null
                      ? null
                      : '${formatGroupedInt(kcalTarget)} kcal',
                  key: const Key('settings-row-fuel'),
                  onTap: () => KcalTargetSheet.show(context),
                ),
                SettingsRow(
                  icon: LucideIcons.wallet,
                  title: 'Wallet',
                  subtitle: 'Budget and categories',
                  trailingValue: walletBudget == null
                      ? null
                      : formatPaisa(walletBudget),
                  key: const Key('settings-row-wallet'),
                  onTap: () => context.push('/wallet/manage'),
                ),
              ],
            ),
            SettingsRowGroup(
              title: 'Coach',
              rows: [
                SettingsRow(
                  icon: LucideIcons.messageSquare,
                  title: 'Coach',
                  subtitle: 'OpenRouter key and model',
                  trailingValue: keyState.hasValue
                      ? (keyState.value != null ? 'Key set' : 'No key')
                      : null,
                  trailingValueColor:
                      keyState.hasValue && keyState.value == null
                      ? colors.alert
                      : null,
                  key: const Key('settings-row-coach'),
                  onTap: () => context.push('/settings/coach'),
                ),
                SettingsRow(
                  icon: LucideIcons.eyeOff,
                  title: 'What Coach sees',
                  subtitle: 'The exact numbers that leave the phone',
                  key: const Key('settings-row-coach-context'),
                  onTap: () => context.push('/insights/coach-context'),
                ),
              ],
            ),
            SettingsRowGroup(
              title: 'Data',
              rows: [
                SettingsRow(
                  icon: LucideIcons.database,
                  title: 'Backup and restore',
                  subtitle: 'Back up your data to a file',
                  trailingValue: backupValue,
                  trailingValueColor: backupOverdue ? colors.alert : null,
                  key: const Key('settings-row-backup'),
                  onTap: () => BackupSheet.show(context),
                ),
                SettingsRow(
                  icon: LucideIcons.info,
                  title: 'About',
                  subtitle: 'Updates, licences and privacy',
                  key: const Key('settings-row-about'),
                  onTap: () => context.push('/about'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  (String, bool) _backupStatus(int? utcMs, DateTime now) {
    if (utcMs == null) return ('Never', true);
    final instant = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final backupDay = KathmanduDay.fromDayKey(KathmanduDay.dayKey(instant));
    final today = KathmanduDay.fromDayKey(KathmanduDay.dayKey(now));
    if (backupDay == null || today == null) return ('Recently', false);
    final days = today.difference(backupDay).inDays;
    if (days <= 0) return ('Today', false);
    if (days == 1) return ('1 day ago', false);
    return ('$days days ago', days > 14);
  }

  String? _currentSemesterLabel(List<PlanItem>? items, String today) {
    if (items == null) return null;
    for (final item in items) {
      if (item.archivedAt != null) continue;
      final from = item.validFrom;
      final until = item.validUntil;
      if (from != null &&
          until != null &&
          today.compareTo(from) >= 0 &&
          today.compareTo(until) <= 0) {
        final start = KathmanduDay.fromDayKey(from);
        final end = KathmanduDay.fromDayKey(until);
        if (start == null || end == null) continue;
        if (start.year == end.year) {
          return '${_monthName(start.month)}–${_monthName(end.month)} '
              '${end.year}';
        }
        return '${_monthName(start.month)} ${start.year}–'
            '${_monthName(end.month)} ${end.year}';
      }
    }
    return null;
  }

  String _monthName(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];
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
