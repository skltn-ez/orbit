import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/orbit_sizes.dart';
import '../theme/orbit_theme.dart';
import 'orbit_header_button.dart';

/// Header row for a pushed page: a circular back button, the title in
/// `pageTitle` (26 — wraps to two lines at most, never ellipsizes) and
/// optional trailing [actions]. Every pushed page uses this so the title
/// size, back button and insets stay identical; spacing comes from
/// [OrbitSizes] (`pageHeaderHeight`, `pageTitleInset`, `pageHeaderGap`).
class OrbitPageHeader extends StatelessWidget {
  const OrbitPageHeader({
    required this.title,
    this.actions = const [],
    this.onBack,
    super.key,
  });

  /// Page title shown next to the back button.
  final String title;

  /// Trailing widgets (icon buttons etc.) shown after the title.
  final List<Widget> actions;

  /// Back action; defaults to `Navigator.maybePop`.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;

    return Row(
      children: [
        OrbitHeaderButton(
          icon: LucideIcons.chevronLeft,
          label: 'Back',
          onTap: onBack ?? () => Navigator.of(context).maybePop(),
        ),
        SizedBox(width: OrbitSizes.pageTitleInset),
        Expanded(
          child: Text(
            title,
            style: text.pageTitle.copyWith(color: colors.ink),
            maxLines: 2,
            overflow: TextOverflow.clip,
          ),
        ),
        for (final action in actions) ...[
          SizedBox(width: OrbitSizes.pageTitleInset),
          action,
        ],
      ],
    );
  }
}

/// Scaffold for pushed pages: `ground` background, safe area, the shared
/// [OrbitPageHeader], then content.
///
/// Pass [body] for a self-scrolling widget (it owns its own padding below
/// the header), or [slivers] for a `CustomScrollView` — a bottom spacer is
/// appended automatically. Header spacing matches the redesign mockups:
/// 40px top inset, 20px side insets, [OrbitSizes.pageHeaderGap] to content.
class OrbitPage extends StatelessWidget {
  const OrbitPage({
    required this.title,
    this.actions = const [],
    this.onBack,
    this.body,
    this.slivers,
    super.key,
  }) : assert(
         body != null || slivers != null,
         'OrbitPage needs a body or slivers',
       );

  /// Title shown in the [OrbitPageHeader].
  final String title;

  /// Trailing header actions.
  final List<Widget> actions;

  /// Back action override; defaults to `Navigator.maybePop`.
  final VoidCallback? onBack;

  /// Content below the header (e.g. a `ListView` with its own padding).
  final Widget? body;

  /// Slivers for a `CustomScrollView` under the header.
  final List<Widget>? slivers;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;

    final content =
        body ??
        CustomScrollView(
          slivers: [
            ...?slivers,
            SliverToBoxAdapter(child: SizedBox(height: space.space6 * 2)),
          ],
        );

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                space.space5,
                space.space6 + space.space4,
                space.space5,
                0,
              ),
              child: OrbitPageHeader(
                title: title,
                actions: actions,
                onBack: onBack,
              ),
            ),
            SizedBox(height: OrbitSizes.pageHeaderGap),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }
}
