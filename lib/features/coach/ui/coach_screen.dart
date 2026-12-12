import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_sizes.dart';
import '../../../core/theme/orbit_space.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_header_button.dart';
import '../../../core/widgets/orbit_snackbar.dart';
import '../data/coach_client.dart';
import '../domain/coach_card_tags.dart';
import '../providers/coach_providers.dart';
import 'coach_reply_view.dart';

/// The Coach chat — Insights → Coach. Sends the "What Coach sees" context
/// block plus the conversation to OpenRouter. History is memory-only.
class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});

  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

/// The four starter questions offered on a fresh chat (values: CoachNew).
const coachStarters = [
  'How was my week?',
  'Why do I keep missing Reading?',
  'Am I eating enough protein?',
  'Where is my money going?',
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

  /// "New chat" clears the conversation and whatever is half-typed.
  void _newChat() {
    _input.clear();
    ref.read(coachChatProvider.notifier).clear();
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
    return Container(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        space.space3,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.surface)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('coach-back'),
            tooltip: 'Back to Insights',
            padding: EdgeInsets.zero,
            iconSize: OrbitSizes.iconLarge,
            icon: Icon(LucideIcons.chevronLeft, color: colors.ink),
            onPressed: () => Navigator.of(context).pop(),
          ),
          SizedBox(width: space.space3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Coach',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.pageTitle.copyWith(color: colors.ink),
                ),
                Row(
                  children: [
                    Icon(
                      LucideIcons.lock,
                      size: OrbitSizes.iconSmall - 2,
                      color: colors.text2,
                    ),
                    SizedBox(width: space.space1 + 1),
                    Flexible(
                      child: Text(
                        'Numbers and names only',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.small.copyWith(
                          color: colors.text2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: space.space3),
          OrbitHeaderButton(
            key: const Key('coach-what-sees'),
            icon: LucideIcons.eye,
            label: 'What Coach sees',
            onTap: () =>
                context.push('/insights/coach-context', extra: period),
          ),
          SizedBox(width: space.space3),
          OrbitHeaderButton(
            key: const Key('coach-new-chat'),
            icon: LucideIcons.plus,
            label: 'New chat',
            onTap: _newChat,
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
    final radius = context.orbitRadius;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(space.space5),
        child: OrbitCard(
          key: const Key('coach-no-key'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: ShapeDecoration(
                  color: colors.surface2,
                  shape: orbitShape(radius.hero),
                ),
                child: Icon(
                  LucideIcons.keyRound,
                  color: colors.ink,
                  size: 26,
                ),
              ),
              SizedBox(height: space.space3),
              Text(
                'Coach needs a key',
                style: text.sheetTitle.copyWith(color: colors.ink),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: space.space2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 290),
                child: Text(
                  'Add your OpenRouter key in Settings. It stays in this '
                  "phone's secure storage and is never backed up.",
                  style: text.body.copyWith(color: colors.text2),
                  textAlign: TextAlign.center,
                ),
              ),
              SizedBox(height: space.space4),
              FilledButton(
                key: const Key('coach-no-key-settings'),
                onPressed: () => context.push('/settings/coach'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: colors.onAccent,
                  minimumSize: const Size(0, OrbitSizes.controlHeight),
                  padding: EdgeInsets.symmetric(horizontal: space.space5),
                  shape: orbitShape(radius.hero),
                ),
                child: Text(
                  'Open Coach settings',
                  style: text.bodyStrong.copyWith(
                    color: colors.onAccent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              SizedBox(height: space.space2),
              Text(
                'Insights work fine without it.',
                style: text.caption.copyWith(color: colors.text3),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatBody extends ConsumerStatefulWidget {
  const _ChatBody({required this.input, required this.onSend});

  final TextEditingController input;
  final void Function(String text) onSend;

  @override
  ConsumerState<_ChatBody> createState() => _ChatBodyState();
}

class _ChatBodyState extends ConsumerState<_ChatBody> {
  final _scroll = ScrollController();

  /// The last message count / status we scrolled for, so a rebuild that
  /// adds nothing new does not yank the list.
  int _seenCount = 0;
  CoachChatStatus _seenStatus = CoachChatStatus.idle;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Keeps the newest bubble in view — the list now grows downwards from
  /// the top instead of being bottom-anchored.
  void _scrollToEndIfChanged(int count, CoachChatStatus status) {
    if (count == _seenCount && status == _seenStatus) return;
    _seenCount = count;
    _seenStatus = status;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final chat = ref.watch(coachChatProvider);
    final messages = chat.messages;
    final sending = chat.status == CoachChatStatus.sending;
    final showError = chat.error != null && !sending;

    _scrollToEndIfChanged(messages.length, chat.status);

    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? _NewChatState(
                  onSend: widget.onSend,
                  showNotice: chat.noticePending,
                )
              : Column(
                  children: [
                    if (chat.noticePending) _PrivacyNotice(space: space),
                    Expanded(
                      child: ListView.builder(
                        key: const Key('coach-messages'),
                        controller: _scroll,
                        // Oldest first, starting at the top of the pane.
                        padding: EdgeInsets.fromLTRB(
                          space.space4,
                          space.space2,
                          space.space4,
                          space.space3,
                        ),
                        itemCount: messages.length +
                            (sending ? 1 : 0) +
                            (showError ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (sending && index == messages.length) {
                            return const _TypingDots();
                          }
                          if (showError && index == messages.length) {
                            return _InlineError(error: chat.error!);
                          }
                          final message = messages[index];
                          if (message.isUser) {
                            return _UserBubble(text: message.text);
                          }
                          return _CoachReplyTile(
                            text: message.text,
                            question: _questionBefore(messages, index),
                            index: index,
                            canRetry: !sending,
                          );
                        },
                      ),
                    ),
                  ],
                ),
        ),
        _Composer(
          controller: widget.input,
          sending: sending,
          onSend: widget.onSend,
          radius: radius,
        ),
      ],
    );
  }

  /// The question that produced the coach reply at [index] — Retry re-asks
  /// exactly this one.
  static String? _questionBefore(List<CoachMessage> messages, int index) {
    for (var i = index - 1; i >= 0; i--) {
      if (messages[i].isUser) return messages[i].text;
    }
    return null;
  }
}

/// The empty chat: the hint and the quick-prompt chips sit at the top of
/// the message pane, not centred in a big empty gap.
/// The fresh-chat state: a short intro plus the four starter questions.
/// Tapping a starter sends it as a real question.
class _NewChatState extends StatelessWidget {
  const _NewChatState({required this.onSend, this.showNotice = false});

  final void Function(String text) onSend;
  final bool showNotice;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showNotice) _PrivacyNotice(space: space),
          Padding(
            padding: EdgeInsets.fromLTRB(
              space.space4,
              space.space6,
              space.space4,
              space.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: ShapeDecoration(
                          color: colors.surface,
                          shape: orbitShape(radius.hero),
                        ),
                        child: Icon(
                          LucideIcons.sparkles,
                          size: 26,
                          color: colors.ink,
                        ),
                      ),
                      SizedBox(height: space.space3),
                      Text(
                        'Ask about your numbers',
                        textAlign: TextAlign.center,
                        style: text.sheetTitle.copyWith(color: colors.ink),
                      ),
                      SizedBox(height: space.space1),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 290),
                        child: Text(
                          'Coach reads counts, streaks and totals. Notes, food '
                          'names and to-dos stay on this phone.',
                          key: const Key('coach-empty-hint'),
                          textAlign: TextAlign.center,
                          style: text.body.copyWith(color: colors.text2),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: space.space5),
                for (final starter in coachStarters)
                  Padding(
                    padding: EdgeInsets.only(bottom: space.space2),
                    child: _StarterRow(
                      label: starter,
                      onTap: () => onSend(starter),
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

/// One starter question row: full-width `surface` row with a chevron.
class _StarterRow extends StatelessWidget {
  const _StarterRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Material(
      color: colors.surface,
      shape: orbitShape(radius.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('coach-starter-$label'),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: space.space3 + 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyStrong.copyWith(
                      color: colors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  LucideIcons.chevronRight,
                  size: OrbitSizes.iconSmall,
                  color: colors.text3,
                ),
              ],
            ),
          ),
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

/// Inline failure under the question: the question bubble is kept, Retry
/// re-sends it, and the safe error category can be expanded.
class _InlineError extends ConsumerStatefulWidget {
  const _InlineError({required this.error});

  final CoachException error;

  @override
  ConsumerState<_InlineError> createState() => _InlineErrorState();
}

class _InlineErrorState extends ConsumerState<_InlineError> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final type = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final error = widget.error;
    final offline = error is CoachOfflineException;
    final sub = offline
        ? "You're offline. Your question is kept."
        : error.message;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space3),
      child: Container(
        key: const Key('coach-error'),
        padding: EdgeInsets.fromLTRB(
          space.space3 + 4,
          space.space3,
          space.space3,
          space.space3,
        ),
        decoration: ShapeDecoration(
          color: colors.surface,
          shape: orbitShape(radius.card),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.wifiOff, size: 18, color: colors.alert),
                SizedBox(width: space.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Couldn't reach Coach",
                        style: type.labelS.copyWith(
                          color: colors.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: space.space1 / 2),
                      Text(
                        sub,
                        style: type.caption.copyWith(
                          color: colors.text2,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: space.space2),
                TextButton(
                  key: const Key('coach-retry'),
                  onPressed: () =>
                      ref.read(coachChatProvider.notifier).retry(),
                  style: TextButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.onAccent,
                    minimumSize: const Size(0, 36),
                    padding: EdgeInsets.symmetric(horizontal: space.space3 + 2),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: orbitShape(radius.chip),
                  ),
                  child: Text(
                    'Retry',
                    style: type.labelS.copyWith(
                      color: colors.onAccent,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            if (error.details != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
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
                    style: type.caption.copyWith(color: colors.text2),
                  ),
                ),
              ),
            if (_showDetails && error.details != null)
              Text(
                error.details!,
                key: const Key('coach-error-details'),
                style: type.caption.copyWith(color: colors.text3),
              ),
          ],
        ),
      ),
    );
  }
}

/// A user message: white `accent` bubble on the right, tail bottom-right.
class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final type = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: EdgeInsets.only(bottom: space.space3),
        padding: EdgeInsets.symmetric(
          horizontal: space.space3 + 4,
          vertical: space.space3,
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        decoration: BoxDecoration(
          color: colors.accent,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(radius.hero),
            topRight: Radius.circular(radius.hero),
            bottomLeft: Radius.circular(radius.hero),
            bottomRight: Radius.circular(space.space1),
          ),
        ),
        child: Text(
          text,
          style: type.bodyStrong.copyWith(color: colors.onAccent),
        ),
      ),
    );
  }
}

/// One coach reply: prose/cards, then Copy and Retry beneath it.
class _CoachReplyTile extends ConsumerWidget {
  const _CoachReplyTile({
    required this.text,
    required this.question,
    required this.index,
    required this.canRetry,
  });

  final String text;
  final String? question;
  final int index;
  final bool canRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = context.orbitText;
    final space = context.orbitSpace;

    return Padding(
      padding: EdgeInsets.only(bottom: space.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          CoachReplyView(
            text: text,
            style: type.body.copyWith(color: context.orbitColors.ink),
          ),
          SizedBox(height: space.space1),
          Row(
            children: [
              _ReplyAction(
                key: Key('coach-reply-copy-$index'),
                label: 'Copy',
                icon: LucideIcons.copy,
                onTap: () => _copy(context),
              ),
              SizedBox(width: space.space2),
              if (question != null)
                _ReplyAction(
                  key: Key('coach-reply-retry-$index'),
                  label: 'Retry',
                  icon: LucideIcons.refreshCw,
                  onTap: canRetry
                      ? () => ref
                            .read(coachChatProvider.notifier)
                            .send(question!)
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: _copyText(text)));
    showOrbitSnackBar(context, 'Copied');
  }
}

/// The prose a Copy tap puts on the clipboard — card tags never copied.
String _copyText(String raw) {
  final prose = [
    for (final part in parseCoachReply(raw))
      if (part is CoachTextPart) part.text,
  ].join('\n\n').trim();
  return prose.isEmpty ? raw.trim() : prose;
}

/// A small bordered Copy/Retry button under a coach reply.
class _ReplyAction extends StatelessWidget {
  const _ReplyAction({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final type = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final enabled = onTap != null;
    final foreground = enabled ? colors.text2 : colors.disabled;

    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 30),
        padding: EdgeInsets.symmetric(horizontal: space.space3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: Colors.transparent,
        foregroundColor: foreground,
        shape: orbitShape(radius.chip, side: BorderSide(color: colors.line)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: OrbitSizes.iconSmall - 2, color: foreground),
          SizedBox(width: space.space1 + 2),
          Text(label, style: type.labelS.copyWith(color: foreground)),
        ],
      ),
    );
  }
}

/// The three dots shown while a reply is on its way (no ticker — final
/// frame only, so tests stay deterministic).
class _TypingDots extends StatelessWidget {
  const _TypingDots();

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;
    final dot = space.space2;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: space.space3),
        padding: EdgeInsets.symmetric(
          horizontal: space.space3 + 4,
          vertical: space.space2 + 2,
        ),
        decoration: ShapeDecoration(
          color: colors.surface,
          shape: orbitShape(radius.hero),
        ),
        child: Semantics(
          label: 'Coach is typing',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) SizedBox(width: space.space1 + 1),
                Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: i == 0
                        ? colors.text3
                        : (i == 1 ? colors.disabled : colors.line),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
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
    final radius = widget.radius;
    final enabled = !widget.sending && _hasText;

    return Container(
      padding: EdgeInsets.fromLTRB(
        space.space4,
        space.space2,
        space.space4,
        space.space6,
      ),
      decoration: BoxDecoration(
        color: colors.ground,
        border: Border(top: BorderSide(color: colors.surface)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              key: const Key('coach-input'),
              controller: widget.controller,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: text.bodyStrong.copyWith(color: colors.ink),
              decoration: InputDecoration(
                hintText: 'Ask about habits, food or money.',
                hintStyle: text.body.copyWith(color: colors.disabled),
                filled: true,
                fillColor: colors.surface,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: space.space3 + 4,
                  vertical: OrbitSizes.fieldPaddingVertical,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius.hero),
                  borderSide: BorderSide(
                    color: colors.line,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius.hero),
                  borderSide: BorderSide(
                    color: colors.line,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(radius.hero),
                  borderSide: BorderSide(
                    color: colors.text2,
                    width: OrbitSizes.fieldBorder,
                  ),
                ),
              ),
              onSubmitted: enabled ? widget.onSend : null,
            ),
          ),
          SizedBox(width: space.space2),
          SizedBox(
            width: OrbitSizes.controlHeight,
            height: OrbitSizes.controlHeight,
            child: IconButton(
              key: const Key('coach-send'),
              onPressed: enabled
                  ? () => widget.onSend(widget.controller.text)
                  : null,
              style: IconButton.styleFrom(
                backgroundColor: colors.accent,
                disabledBackgroundColor: colors.surface2,
                foregroundColor: colors.onAccent,
                disabledForegroundColor: colors.disabled,
                minimumSize: const Size(
                  OrbitSizes.controlHeight,
                  OrbitSizes.controlHeight,
                ),
                padding: EdgeInsets.zero,
                shape: orbitShape(radius.hero),
              ),
              icon: const Icon(LucideIcons.arrowUp, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

