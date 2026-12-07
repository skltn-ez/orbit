import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/profile/data/profile_repository.dart';

void main() {
  final fixedInstant = DateTime.utc(2026, 3, 10, 12);
  late AppDatabase db;
  late ProfileRepository repo;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    repo = ProfileRepository(db, () => fixedInstant);
  });

  tearDown(() => db.close());

  test('profile is null before first save', () async {
    expect(await repo.getProfile(), isNull);
    expect(await repo.watchProfile().first, isNull);
  });

  test('saveProfile creates the single row with clock-based updatedAt', () async {
    await repo.saveProfile(
      name: 'Sira',
      heightCm: 170.5,
      birthYear: 2000,
      kcalTarget: 2200,
      proteinTargetG: 120,
    );
    final profile = await repo.getProfile();
    expect(profile, isNotNull);
    expect(profile!.id, 1);
    expect(profile.name, 'Sira');
    expect(profile.heightCm, 170.5);
    expect(profile.birthYear, 2000);
    expect(profile.kcalTarget, 2200);
    expect(profile.proteinTargetG, 120);
    expect(profile.updatedAt, fixedInstant.millisecondsSinceEpoch);
  });

  test('saveProfile replaces the same row, never adds a second', () async {
    await repo.saveProfile(name: 'Sira', kcalTarget: 2200);
    await repo.saveProfile(name: 'Sira K.', kcalTarget: 2000);
    final rows = await db.select(db.profile).get();
    expect(rows, hasLength(1));
    expect(rows.single.name, 'Sira K.');
    expect(rows.single.kcalTarget, 2000);
  });

  test('watchProfile emits on save', () async {
    final emissions = <ProfileData?>[];
    final sub = repo.watchProfile().listen(emissions.add);
    addTearDown(sub.cancel);

    await repo.saveProfile(name: 'Sira');
    await pumpEventQueue();
    expect(emissions.last?.name, 'Sira');
  });
}
