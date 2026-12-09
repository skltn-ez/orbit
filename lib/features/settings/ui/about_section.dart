import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/app_version.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/update/update_checker.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/widgets/orbit_card.dart';

/// Settings → About: the running version, the update-check toggle and a
/// manual "Check now".
class AboutSection extends ConsumerStatefulWidget {
  const AboutSection({super.key});

  @override
  ConsumerState<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends ConsumerState<AboutSection> {
  bool _checking = false;

  Future<void> _checkNow() async {
    if (_checking) return;
    setState(() => _checking = true);
    UpdateInfo? info;
    try {
      info = await ref.read(updateProvider.notifier).checkNow();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (info != null && isNewerVersion(info.version, kAppVersion)) {
      messenger.showSnackBar(
        SnackBar(content: Text('Orbit ${info.version} is available')),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(content: Text("You're up to date")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final state = ref.watch(updateProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ABOUT', style: text.label.copyWith(color: colors.muted)),
        SizedBox(height: space.space2),
        OrbitCard(
          child: Row(
            children: [
              Icon(LucideIcons.info, color: colors.muted, size: 22),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  'Version',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              Text(
                kAppVersion,
                key: const Key('about-version'),
                style: text.caption.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
        SizedBox(height: space.space3),
        OrbitCard(
          child: Row(
            children: [
              Icon(LucideIcons.refreshCw, color: colors.habit, size: 22),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  'Check for updates',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              Switch(
                key: const Key('about-update-toggle'),
                value: state.enabled,
                activeThumbColor: colors.onBlock,
                activeTrackColor: colors.habit,
                inactiveThumbColor: colors.muted,
                inactiveTrackColor: colors.surface,
                onChanged: (value) =>
                    ref.read(updateProvider.notifier).setEnabled(value),
              ),
            ],
          ),
        ),
        SizedBox(height: space.space3),
        OrbitCard(
          onTap: _checking ? null : _checkNow,
          child: Row(
            children: [
              Icon(LucideIcons.download, color: colors.habit, size: 22),
              SizedBox(width: space.space3),
              Expanded(
                child: Text(
                  'Check now',
                  style: text.rowTitle.copyWith(color: colors.ink),
                ),
              ),
              if (_checking)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.habit,
                  ),
                )
              else
                Icon(LucideIcons.chevronRight, color: colors.muted, size: 18),
            ],
          ),
        ),
      ],
    );
  }
}
