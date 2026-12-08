import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../core/theme/orbit_colors.dart';
import '../../../core/theme/orbit_radius.dart';
import '../../../core/theme/orbit_text.dart';
import '../../../core/theme/orbit_theme.dart';
import '../../../core/widgets/orbit_card.dart';
import '../../../core/widgets/orbit_sheet.dart';
import '../../../core/widgets/segmented_selector.dart';
import '../../insights/engine/insights_engine.dart' show InsightsPeriod;
import '../data/coach_client.dart';
import '../data/coach_key_store.dart';
import '../providers/coach_providers.dart';

/// Settings → Coach: API key (secure storage), model choice and the
/// default period for the chat. Pushed on top of Settings.
class CoachSettingsScreen extends ConsumerStatefulWidget {
  const CoachSettingsScreen({super.key});

  @override
  ConsumerState<CoachSettingsScreen> createState() =>
      _CoachSettingsScreenState();
}

class _CoachSettingsScreenState extends ConsumerState<CoachSettingsScreen> {
  final _keyController = TextEditingController();
  final _modelController = TextEditingController();
  bool _keyBusy = false;
  bool _modelBusy = false;
  bool _modelsLoading = false;
  String? _modelSeeded;

  @override
  void dispose() {
    _keyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Snackbars can't host an expander, so the safe error category is
  /// appended inline — still never the key or a response body.
  void _errorSnack(CoachException error) {
    final details = error.details;
    _snack(details == null ? error.message : '${error.message} ($details)');
  }

  Future<void> _saveKey() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) return;
    setState(() => _keyBusy = true);
    try {
      await ref.read(coachApiKeyProvider.notifier).save(key);
      _keyController.clear();
      _snack('Key saved.');
    } catch (_) {
      _snack('Could not save the key — try again.');
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _removeKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = context.orbitColors;
        final text = context.orbitText;
        return AlertDialog(
          backgroundColor: colors.surface,
          title: Text(
            'Remove the Coach key?',
            style: text.rowTitle.copyWith(color: colors.ink),
          ),
          content: Text(
            'The Coach will stop working until you add a key again.',
            style: text.body.copyWith(color: colors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Cancel',
                style: text.body.copyWith(color: colors.muted),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                'Remove',
                style: text.label.copyWith(color: colors.alert),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _keyBusy = true);
    try {
      await ref.read(coachApiKeyProvider.notifier).remove();
      _snack('Key removed.');
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _testConnection() async {
    setState(() => _keyBusy = true);
    try {
      await ref.read(coachClientProvider).testConnection();
      _snack('Connection works.');
    } on CoachException catch (error) {
      _errorSnack(error);
    } finally {
      if (mounted) setState(() => _keyBusy = false);
    }
  }

  Future<void> _saveModel() async {
    final model = _modelController.text.trim();
    if (model.isEmpty) return;
    setState(() => _modelBusy = true);
    try {
      final settings = await ref.read(coachSettingsProvider.future);
      await ref
          .read(coachSettingsProvider.notifier)
          .save(settings.copyWith(model: model));
      _snack('Model saved.');
    } finally {
      if (mounted) setState(() => _modelBusy = false);
    }
  }

  Future<void> _loadFreeModels() async {
    setState(() => _modelsLoading = true);
    List<String> models;
    try {
      models = await ref.read(coachClientProvider).fetchFreeModels();
    } on CoachException catch (error) {
      if (mounted) setState(() => _modelsLoading = false);
      _errorSnack(error);
      return;
    } catch (_) {
      if (mounted) setState(() => _modelsLoading = false);
      _snack('Could not load models.');
      return;
    }
    if (!mounted) return;
    setState(() => _modelsLoading = false);
    if (models.isEmpty) {
      _snack('No free models found right now.');
      return;
    }
    final picked = await showOrbitSheet<String>(
      context,
      builder: (context) {
        final colors = context.orbitColors;
        final text = context.orbitText;
        final space = context.orbitSpace;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: space.space5,
              right: space.space5,
              top: space.space4,
              bottom: space.space4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Free models',
                  style: text.screenTitle.copyWith(color: colors.ink),
                ),
                SizedBox(height: space.space2),
                Text(
                  'Zero prompt and completion price on OpenRouter.',
                  style: text.caption.copyWith(color: colors.muted),
                ),
                SizedBox(height: space.space3),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final id in models)
                        ListTile(
                          dense: true,
                          title: Text(
                            id,
                            style: text.body.copyWith(color: colors.ink),
                          ),
                          onTap: () => Navigator.of(context).pop(id),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() => _modelBusy = true);
    try {
      final settings = await ref.read(coachSettingsProvider.future);
      await ref
          .read(coachSettingsProvider.notifier)
          .save(settings.copyWith(model: picked));
      _modelController.text = picked;
      _snack('Model saved.');
    } finally {
      if (mounted) setState(() => _modelBusy = false);
    }
  }

  Future<void> _setPeriod(InsightsPeriod period) async {
    final settings = await ref.read(coachSettingsProvider.future);
    if (settings.period == period) return;
    await ref
        .read(coachSettingsProvider.notifier)
        .save(settings.copyWith(period: period));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.orbitColors;
    final text = context.orbitText;
    final space = context.orbitSpace;
    final radius = context.orbitRadius;

    final keyAsync = ref.watch(coachApiKeyProvider);
    final settingsAsync = ref.watch(coachSettingsProvider);
    final key = keyAsync.value;
    final settings = settingsAsync.value;

    // Seed the model field once settings arrive (never clobber typing).
    if (settings != null && _modelSeeded != settings.model) {
      _modelSeeded = settings.model;
      if (_modelController.text.isEmpty) {
        _modelController.text = settings.model;
      }
    }

    return Scaffold(
      backgroundColor: colors.ground,
      appBar: AppBar(
        backgroundColor: colors.ground,
        foregroundColor: colors.ink,
        title: Text(
          'Coach',
          style: text.screenTitle.copyWith(color: colors.ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: space.space5,
            vertical: space.space4,
          ),
          children: [
            _sectionLabel(text, colors, 'API key'),
            SizedBox(height: space.space2),
            OrbitCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (keyAsync.isLoading)
                    const Center(child: CircularProgressIndicator())
                  else if (key == null || key.isEmpty) ...[
                    TextField(
                      key: const Key('coach-key-field'),
                      controller: _keyController,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: text.body.copyWith(color: colors.ink),
                      decoration: _decoration(
                        'Paste your OpenRouter key (sk-or-…)',
                        colors,
                        text,
                        radius,
                      ),
                    ),
                    SizedBox(height: space.space3),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        key: const Key('coach-key-save'),
                        onPressed: _keyBusy ? null : _saveKey,
                        child: const Text('Save key'),
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Icon(
                          LucideIcons.keyRound,
                          color: colors.habit,
                          size: 20,
                        ),
                        SizedBox(width: space.space3),
                        Expanded(
                          child: Text(
                            maskCoachKey(key),
                            key: const Key('coach-key-masked'),
                            style: text.body.copyWith(color: colors.ink),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: space.space3),
                    Wrap(
                      spacing: space.space3,
                      runSpacing: space.space2,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('coach-key-test'),
                          onPressed: _keyBusy ? null : _testConnection,
                          icon: const Icon(LucideIcons.wifi, size: 16),
                          label: const Text('Test connection'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('coach-key-remove'),
                          onPressed: _keyBusy ? null : _removeKey,
                          icon: const Icon(LucideIcons.trash2, size: 16),
                          label: const Text('Remove key'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: space.space4),
            _sectionLabel(text, colors, 'Model'),
            SizedBox(height: space.space2),
            OrbitCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('coach-model-field'),
                    controller: _modelController,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: text.body.copyWith(color: colors.ink),
                    decoration: _decoration(
                      'model id, e.g. provider/name:free',
                      colors,
                      text,
                      radius,
                    ),
                  ),
                  SizedBox(height: space.space3),
                  Wrap(
                    spacing: space.space3,
                    runSpacing: space.space2,
                    children: [
                      FilledButton(
                        key: const Key('coach-model-save'),
                        onPressed: _modelBusy ? null : _saveModel,
                        child: const Text('Save model'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('coach-models-load'),
                        onPressed:
                            _modelsLoading || key == null || key.isEmpty
                            ? null
                            : _loadFreeModels,
                        icon: _modelsLoading
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(LucideIcons.download, size: 16),
                        label: const Text('Load free models'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: space.space4),
            _sectionLabel(text, colors, 'Default period'),
            SizedBox(height: space.space2),
            OrbitCard(
              child: settingsAsync.isLoading || settings == null
                  ? const Center(child: CircularProgressIndicator())
                  : SegmentedSelector(
                      key: const Key('coach-period-default'),
                      segments: const [
                        OrbitSegment(label: 'Week'),
                        OrbitSegment(label: '30 days'),
                      ],
                      selectedIndex: settings.period == InsightsPeriod.week
                          ? 0
                          : 1,
                      accentColor: colors.habit,
                      onSelected: (index) => _setPeriod(
                        index == 0
                            ? InsightsPeriod.week
                            : InsightsPeriod.thirtyDays,
                      ),
                    ),
            ),
            SizedBox(height: space.space4),
            Text(
              'Only the data shown under "What Coach sees" and your chat '
              'messages are sent to OpenRouter. Notes, food names and '
              'transaction details never leave the phone.',
              style: text.caption.copyWith(color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(OrbitText text, OrbitColors colors, String label) =>
      Text(
        label.toUpperCase(),
        style: text.label.copyWith(color: colors.muted),
      );

  InputDecoration _decoration(
    String hint,
    OrbitColors colors,
    OrbitText text,
    OrbitRadius radius,
  ) => InputDecoration(
    hintText: hint,
    hintStyle: text.body.copyWith(color: colors.muted),
    filled: true,
    fillColor: colors.surface,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.radiusSm),
      borderSide: BorderSide(color: colors.habit, width: 1.5),
    ),
  );
}
