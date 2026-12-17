import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/app_version.dart';
import '../../../core/platform/open_url.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/update/update_installer.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/widgets/appear_on_mount.dart';
import '../../../core/widgets/orbit_button.dart';
import '../../../core/widgets/orbit_card.dart';

/// The update card above the hero on Today. It shows only when a newer
/// release exists, checks are enabled, and the user has not tapped
/// "Later" for this version.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateProvider);
    final info = state.info;
    if (!state.showBanner || info == null) {
      return const SizedBox.shrink();
    }

    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final opener = ref.read(urlOpenerProvider);
    final installer = ref.read(updateInstallerProvider);
    final controller = ref.read(updateProvider.notifier);

    Future<void> openUpdate() async {
      final tag = releaseTagFor(info);
      if (tag != null && await installer.install(tag)) return;
      final url = info.apkUrl ?? info.releasePageUrl;
      if (url.isEmpty) return;
      await opener.open(url);
    }

    return AppearOnMount(
      key: ValueKey('update-banner-${info.version}'),
      child: OrbitCard(
        padding: EdgeInsets.all(space.space4),
        borderRadius: radius.radiusMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  LucideIcons.download,
                  color: colors.habit,
                  size: OrbitSizes.iconXLarge,
                ),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Orbit ${info.version} is available',
                        key: const Key('update-banner-title'),
                        style: text.rowTitle.copyWith(color: colors.ink),
                      ),
                      Text(
                        'You have $kAppVersion',
                        style: text.caption.copyWith(color: colors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: space.space3),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: space.space2,
              runSpacing: space.space2,
              children: [
                OrbitButton(
                  key: const Key('update-banner-later'),
                  label: 'Later',
                  variant: OrbitButtonVariant.text,
                  size: OrbitButtonSize.compact,
                  onPressed: () => controller.dismiss(info.version),
                ),
                OrbitButton(
                  key: const Key('update-banner-update'),
                  label: 'Update',
                  size: OrbitButtonSize.compact,
                  onPressed: openUpdate,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
