import 'package:flutter/material.dart';

import '../theme/orbit_theme.dart';
import 'segmented_selector.dart';

/// A [SegmentedSelector] synced with a horizontally swipeable [PageView]:
/// the pill follows the page position and tapping a segment animates to it.
class SegmentPager extends StatefulWidget {
  const SegmentPager({
    required this.segments,
    required this.children,
    required this.accentColor,
    this.initialIndex = 0,
    this.onPageChanged,
    super.key,
  }) : assert(
          segments.length == children.length,
          'segments and children must have the same length',
        );

  final List<OrbitSegment> segments;
  final List<Widget> children;

  /// The owner/area colour of the selected pill.
  final Color accentColor;

  final int initialIndex;
  final ValueChanged<int>? onPageChanged;

  @override
  State<SegmentPager> createState() => _SegmentPagerState();
}

class _SegmentPagerState extends State<SegmentPager> {
  late final PageController _controller;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    if (_controller.hasClients) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? get _position =>
      _controller.hasClients ? _controller.page : null;

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;

    return Column(
      children: [
        SegmentedSelector(
          segments: widget.segments,
          selectedIndex: _index,
          position: _position,
          accentColor: widget.accentColor,
          onSelected: (i) {
            _controller.animateToPage(
              i,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            );
          },
        ),
        SizedBox(height: space.space3),
        Expanded(
          child: PageView(
            controller: _controller,
            onPageChanged: (i) {
              setState(() => _index = i);
              widget.onPageChanged?.call(i);
            },
            children: widget.children,
          ),
        ),
      ],
    );
  }
}
