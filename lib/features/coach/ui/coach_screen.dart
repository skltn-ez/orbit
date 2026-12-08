import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../insights/engine/insights_engine.dart' show InsightsPeriod;
import '../data/coach_client.dart';
import '../providers/coach_providers.dart';

/// The Coach chat — Insights → Coach. Sends the "What Coach sees" context
/// block plus the conversation to OpenRouter. History is memory-only.
class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

/// Quick-prompt chips shown above the composer while the chat is empty.
const coachQuickPrompts = [
  'How was my week?',
  'Which habit needs attention?',
  'Where is my money going?',
  'Am I eating on target?',
];

class _CoachScreenState extends ConsumerState<CoachScreen> {
  final _input = TextEditingController();
  bool _periodSeeded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref.read(coachChatProvider.notifier).initNotice();
      if (!mounted || _periodSeeded) return;
      _periodSeeded = true;
      final settings = await ref.read(coachSettingsProvider.future);
      if (!mounted) return;
      ref.read(coachPeriodProvider.notifier).state = settings.period;
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    _input.clear();
    ref.read(coachChatProvider.notifier).send(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final keyAsync = ref.watch(coachApiKeyProvider);

    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Column(
          children: [
            _header(colors, text, space),
            Expanded(
              child: keyAsync.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : keyAsync.value == null || keyAsync.value!.isEmpty
                  ? _NoKeyCard(space: space)
                  : _ChatBody(input: _input, onSend: _send),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(OrbitColors colors, OrbitText text, OrbitSpace space) {
    final period = ref.watch(coachPeriodProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space3,
        space.space2,
        space.space5,
        space.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('coach-back'),
                icon: Icon(LucideIcons.arrowLeft, color: colors.ink),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(
                  'Coach',
                  style: text.screenTitle.copyWith(color: colors.ink),
                ),
              ),
              IconButton(
                key: const Key('coach-clear'),
                tooltip: 'Clear chat',
                icon: Icon(LucideIcons.trash2, color: colors.muted),
                onPressed: () =>
                    ref.read(coachChatProvider.notifier).clear(),
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.only(left: space.space3),
            child: Row(
              children: [
                SizedBox(
                  width: 220,
                  child: SegmentedSelector(
                    key: const Key('coach-period'),
                    segments: const [
                      OrbitSegment(label: 'Week'),
                      OrbitSegment(label: '30 days'),
                    ],
                    selectedIndex: period == InsightsPeriod.week ? 0 : 1,
                    accentColor: colors.habit,
                    onSelected: (index) =>
                        ref.read(coachPeriodProvider.notifier).state =
                            index == 0
                            ? InsightsPeriod.week
                            : InsightsPeriod.thirtyDays,
                  ),
                ),
                SizedBox(width: space.space3),
                TextButton.icon(
                  key: const Key('coach-what-sees'),
                  onPressed: () => context.push(
                    '/insights/coach-context',
                    extra: period,
                  ),
                  icon: Icon(LucideIcons.eye, size: 16, color: colors.habit),
                  label: Text(
                    'What Coach sees',
                    style: text.caption.copyWith(color: colors.habit),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when no OpenRouter key is saved — the chat itself stays hidden.
class _NoKeyCard extends StatelessWidget {
  const _NoKeyCard({required this.space});

  final OrbitSpace space;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(space.space5),
        child: OrbitCard(
          key: const Key('coach-no-key'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.sparkles, color: colors.habit, size: 32),
              SizedBox(height: space.space3),
              Text(
                'Coach needs an OpenRouter key',
                style: text.rowTitle.copyWith(color: colors.ink),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: space.space2),
              Text(
                'Add your key in Settings → Coach. It is stored in the '
                'phone\'s encrypted storage and never leaves it except as '
                'the request signature.',
                style: text.body.copyWith(color: colors.muted),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: space.space4),
              FilledButton.icon(
                key: const Key('coach-no-key-settings'),
                onPressed: () => context.push('/settings/coach'),
                icon: const Icon(LucideIcons.settings, size: 18),
                label: const Text('Open Coach settings'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatBody extends ConsumerWidget {
  const _ChatBody({required this.input, required this.onSend});

  final TextEditingController input;
  final void Function(String text) onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final chat = ref.watch(coachChatProvider);

    final messages = chat.messages;

    return Column(
      children: [
        if (chat.noticePending) _PrivacyNotice(space: space),
        Expanded(
          child: messages.isEmpty && chat.status == CoachChatStatus.idle
              ? _EmptyHints(space: space)
              : ListView.builder(
                  key: const Key('coach-messages'),
                  reverse: true,
                  padding: EdgeInsets.symmetric(
                    horizontal: space.space4,
                    vertical: space.space3,
                  ),
                  itemCount:
                      messages.length + (chat.status == CoachChatStatus.sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    // reverse:true — index 0 is the newest row.
                    if (index == 0 && chat.status == CoachChatStatus.sending) {
                      return _Bubble(
                        isUser: false,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.muted,
                              ),
                            ),
                            SizedBox(width: space.space2),
                            Text(
                              'Coach is thinking…',
                              style: text.caption.copyWith(
                                color: colors.muted,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    // reverse:true — index 0 is the newest row. With the
                    // sending indicator at index 0, message rows shift by 1.
                    final offset = chat.status == CoachChatStatus.sending ? 1 : 0;
                    final messageIndex =
                        messages.length - 1 - index + offset;
                    final message = messages[messageIndex];
                    return _Bubble(
                      isUser: message.isUser,
                      child: Text(
                        message.text,
                        style: text.body.copyWith(
                          color: message.isUser
                              ? colors.onBlock
                              : colors.ink,
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (chat.error != null) _ErrorBar(error: chat.error!),
        _Composer(
          controller: input,
          sending: chat.status == CoachChatStatus.sending,
          onSend: onSend,
          radius: radius,
        ),
      ],
    );
  }
}

class _EmptyHints extends StatelessWidget {
  const _EmptyHints({required this.space});

  final OrbitSpace space;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(space.space5),
        child: Text(
          'Ask about your habits, food, money or plan. The coach only '
          'sees the numbers on the Insights cards — tap a quick prompt '
          'below to start.',
          key: const Key('coach-empty-hint'),
          style: text.body.copyWith(color: colors.muted),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// One-time privacy notice shown before the first send.
class _PrivacyNotice extends ConsumerWidget {
  const _PrivacyNotice({required this.space});

  final OrbitSpace space;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final period = ref.watch(coachPeriodProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        0,
      ),
      child: OrbitCard(
        key: const Key('coach-privacy-notice'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.eye, color: colors.habit, size: 20),
            SizedBox(width: space.space3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Before you send: Orbit shares only the "What Coach '
                    'sees" numbers and your messages with OpenRouter. '
                    'Notes, food names and transaction details never '
                    'leave the phone.',
                    style: text.caption.copyWith(color: colors.ink),
                  ),
                  SizedBox(height: space.space1),
                  TextButton(
                    key: const Key('coach-privacy-link'),
                    onPressed: () => context.push(
                      '/insights/coach-context',
                      extra: period,
                    ),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'See exactly what is sent',
                      style: text.caption.copyWith(color: colors.habit),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBar extends ConsumerStatefulWidget {
  const _ErrorBar({required this.error});

  final CoachException error;

  @override
  ConsumerState<_ErrorBar> createState() => _ErrorBarState();
}

class _ErrorBarState extends ConsumerState<_ErrorBar> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final error = widget.error;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: space.space4,
        vertical: space.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  error.message,
                  key: const Key('coach-error'),
                  style: text.caption.copyWith(color: colors.alert),
                ),
              ),
              if (error.details != null)
                TextButton(
                  key: const Key('coach-error-details-toggle'),
                  onPressed: () =>
                      setState(() => _showDetails = !_showDetails),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    _showDetails ? 'Hide' : 'Details',
                    style: text.caption.copyWith(color: colors.habit),
                  ),
                ),
              TextButton(
                key: const Key('coach-retry'),
                onPressed: () =>
                    ref.read(coachChatProvider.notifier).retry(),
                child: Text(
                  'Retry',
                  style: text.label.copyWith(color: colors.habit),
                ),
              ),
            ],
          ),
          if (_showDetails && error.details != null)
            Padding(
              padding: EdgeInsets.only(top: space.space1),
              child: Text(
                error.details!,
                key: const Key('coach-error-details'),
                style: text.caption.copyWith(color: colors.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.isUser, required this.child});

  final bool isUser;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: space.space2),
        padding: EdgeInsets.symmetric(
          horizontal: space.space3,
          vertical: space.space2,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        decoration: BoxDecoration(
          color: isUser ? colors.habit : colors.surface,
          borderRadius: BorderRadius.circular(radius.radiusMd),
        ),
        child: child,
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
    required this.radius,
  });

  final TextEditingController controller;
  final bool sending;
  final void Function(String text) onSend;
  final OrbitRadius radius;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final has = widget.controller.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final chat = ref.watch(coachChatProvider);
    final showChips = chat.messages.isEmpty;

    return Container(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        space.space3,
      ),
      decoration: BoxDecoration(
        color: colors.ground,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showChips)
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final prompt in coachQuickPrompts)
                    Padding(
                      padding: EdgeInsets.only(right: space.space2),
                      child: ActionChip(
                        key: Key('coach-quick-$prompt'),
                        label: Text(
                          prompt,
                          style: text.caption.copyWith(color: colors.ink),
                        ),
                        backgroundColor: colors.surface,
                        side: BorderSide(color: colors.hairline),
                        onPressed: widget.sending
                            ? null
                            : () => widget.onSend(prompt),
                      ),
                    ),
                ],
              ),
            ),
          if (showChips) SizedBox(height: space.space2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('coach-input'),
                  controller: widget.controller,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: text.body.copyWith(color: colors.ink),
                  decoration: InputDecoration(
                    hintText: 'Ask the coach…',
                    hintStyle: text.body.copyWith(color: colors.muted),
                    filled: true,
                    fillColor: colors.surface,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: space.space3,
                      vertical: space.space3,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.radius.radiusMd),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.radius.radiusMd),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(widget.radius.radiusMd),
                      borderSide: BorderSide(color: colors.habit, width: 1.5),
                    ),
                  ),
                  onSubmitted: widget.sending ? null : widget.onSend,
                ),
              ),
              SizedBox(width: space.space2),
              IconButton.filled(
                key: const Key('coach-send'),
                onPressed: widget.sending || !_hasText
                    ? null
                    : () => widget.onSend(widget.controller.text),
                icon: const Icon(LucideIcons.send, size: 18),
                style: IconButton.styleFrom(backgroundColor: colors.habit),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

