import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../insights/engine/insights_engine.dart' show InsightsPeriod;

/// The default model used until the owner picks another (a free OpenRouter
/// model — `Load free models` lists the current zero-price options).
const defaultCoachModel = 'meta-llama/llama-3.3-70b-instruct:free';

/// Non-secret Coach preferences: which model to call and which period the
/// chat summarises. Stored as `coach-settings.json` in the app documents
/// directory — NOT in secure storage (nothing here is a secret) and NOT in
/// the database (no schema change).
class CoachSettings {
  const CoachSettings({
    required this.model,
    required this.period,
    this.noticeSeen = false,
  });

  final String model;
  final InsightsPeriod period;

  /// Whether the first-send privacy notice has already been shown. Persisted
  /// so it is truly one-time across app launches.
  final bool noticeSeen;

  CoachSettings copyWith({
    String? model,
    InsightsPeriod? period,
    bool? noticeSeen,
  }) => CoachSettings(
    model: model ?? this.model,
    period: period ?? this.period,
    noticeSeen: noticeSeen ?? this.noticeSeen,
  );

  Map<String, Object?> toJson() => {
    'model': model,
    'period': period == InsightsPeriod.week ? 'week' : '30d',
    'noticeSeen': noticeSeen,
  };

  static CoachSettings fromJson(Map<String, Object?> json) => CoachSettings(
    model: (json['model'] as String?)?.trim().isNotEmpty == true
        ? (json['model'] as String).trim()
        : defaultCoachModel,
    period: json['period'] == '30d'
        ? InsightsPeriod.thirtyDays
        : InsightsPeriod.week,
    noticeSeen: json['noticeSeen'] == true,
  );
}

/// Reads/writes [CoachSettings] as a small JSON file.
class CoachSettingsStore {
  CoachSettingsStore(this.documentsDirectory);

  final Directory documentsDirectory;

  File get _file => File(
    p.join(documentsDirectory.path, 'coach-settings.json'),
  );

  static const _defaults = CoachSettings(
    model: defaultCoachModel,
    period: InsightsPeriod.week,
  );

  /// Current settings, or defaults when the file is missing/unreadable.
  Future<CoachSettings> read() async {
    try {
      final raw = await _file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, Object?>) return CoachSettings.fromJson(decoded);
    } on FileSystemException {
      // Missing file — defaults below.
    } on FormatException {
      // Corrupt file — defaults below.
    }
    return _defaults;
  }

  Future<void> write(CoachSettings settings) async {
    await documentsDirectory.create(recursive: true);
    await _file.writeAsString(jsonEncode(settings.toJson()));
  }
}
