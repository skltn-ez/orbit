import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/app_version.dart';
import '../../../core/platform/open_url.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/update/update_checker.dart';
import '../../../core/update/update_installer.dart';
import '../../../core/update/update_providers.dart';
import '../../../core/widgets/orbit_button.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_snackbar.dart';

const double _logoSize = OrbitSizes.controlTall;
const double _logoIconSize = 28;
const double _checkNowSpinner = OrbitSizes.iconSmall;

/// The Orbit identity card at the top of Settings: logo tile, app name,
/// the running version with its update state, and a manual "Check now".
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
    UpdateCheckResult? result;
    try {
      result = await ref.read(updateProvider.notifier).checkNow();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
    if (!mounted) return;
    if (result != null && !result.failed) {
      final info = result.info;
      if (info != null && isNewerVersion(info.version, kAppVersion)) {
        showOrbitSnackBar(
          context,
          'Orbit ${info.version} is available',
          actionLabel: 'Install',
          onAction: () => _installUpdate(info),
        );
      } else {
        showOrbitSnackBar(context, "You're up to date");
      }
    } else {
      showOrbitSnackBar(context, "Couldn't reach GitHub. Try again later.");
    }
  }

  /// The snackbar's Install action: native download+install first,
  /// urlOpener as the fallback (same rule as the Today banner).
  Future<void> _installUpdate(UpdateInfo info) async {
    final installer = ref.read(updateInstallerProvider);
    final opener = ref.read(urlOpenerProvider);
    final tag = releaseTagFor(info);
    if (tag != null && await installer.install(tag)) return;
    final url = info.apkUrl ?? info.releasePageUrl;
    if (url.isNotEmpty) await opener.open(url);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final state = ref.watch(updateProvider);
    final info = state.info;
    final newer = info != null && isNewerVersion(info.version, kAppVersion);
    final versionLine = newer
        ? 'v$kAppVersion · v${info.version} available'
        : 'v$kAppVersion · up to date';

    final logo = Container(
      width: _logoSize,
      height: _logoSize,
      decoration: ShapeDecoration(
        color: colors.ink,
        shape: orbitShape(radius.hero),
      ),
      child: Icon(
        LucideIcons.orbit,
        size: _logoIconSize,
        color: colors.onAccent,
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Orbit', style: text.section.copyWith(color: colors.ink)),
        SizedBox(height: space.space1 * 0.5),
        Text(
          versionLine,
          key: const Key('orbit-version'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.caption.copyWith(color: colors.text2),
        ),
        if (newer) ...[
          SizedBox(height: space.space2),
          _InstallButton(
            version: info.version,
            onTap: () => _installUpdate(info),
          ),
        ],
      ],
    );

    return OrbitCard(
      borderRadius: radius.hero,
      padding: EdgeInsets.all(space.space4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 320) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    logo,
                    SizedBox(width: space.space3 + space.space1),
                    Expanded(child: details),
                  ],
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _CheckNowButton(checking: _checking, onTap: _checkNow),
                ),
              ],
            );
          }
          return Row(
            children: [
              logo,
              SizedBox(width: space.space3 + space.space1),
              Expanded(child: details),
              SizedBox(width: space.space2),
              _CheckNowButton(checking: _checking, onTap: _checkNow),
            ],
          );
        },
      ),
    );
  }
}

/// The white "Install vX" CTA under the version line: accent fill,
/// onAccent text, 48dp — shown whenever a newer release is known,
/// regardless of "Later" or the Updates pref.
class _InstallButton extends StatelessWidget {
  const _InstallButton({required this.version, required this.onTap});

  final String version;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OrbitButton(
    key: const Key('orbit-install'),
    label: 'Install v$version',
    expand: true,
    onPressed: onTap,
  );
}

class _CheckNowButton extends StatelessWidget {
  const _CheckNowButton({required this.checking, required this.onTap});

  final bool checking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: OrbitSizes.controlHeight,
      child: Center(
        child: checking
            ? SizedBox(
                width: _checkNowSpinner,
                height: _checkNowSpinner,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.orbitColors.ink,
                ),
              )
            : IntrinsicWidth(
                child: OrbitButton(
                  label: 'Check now',
                  variant: OrbitButtonVariant.secondary,
                  size: OrbitButtonSize.compact,
                  onPressed: onTap,
                ),
              ),
      ),
    );
  }
}
