import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orbit/core/db/app_database.dart';
import 'package:orbit/features/focus/data/focus_repository.dart';
import 'package:orbit/features/focus/domain/focus_engine.dart';
import 'package:orbit/features/focus/providers/focus_providers.dart';

void main() {
  late AppDatabase db;
  late FocusRepository repo;
  late FocusController controller;
  late DateTime currentTime;

  setUp(() {
    db = AppDatabase.test(NativeDatabase.memory());
    currentTime = DateTime(2026, 1, 1, 10, 0);
    repo = FocusRepository(db, () => currentTime);
    controller = FocusController(
      repo,
      FocusEngine(clock: () => currentTime),
    );
  });

  tearDown(() async {
    await db.close();
  });

  void advance(Duration d) => currentTime = currentTime.add(d);

  Future<List<FocusSession>> rows() => db.select(db.focusSessions).get();

  group('start / pause / resume', () {
    test('start persists an active session with mode defaults', () async {
      final session = await controller.start(mode: FocusMode.pomodoro);
      expect(session.mode, FocusMode.pomodoro);
      expect(session.plannedMin, 25);
      expect(session.breakMin, 5);
      expect(session.rounds, 4);
      expect(session.round, 1);
      expect(session.phase, FocusPhase.focus);

      final restored = await repo.getActiveSession();
      expect(restored!.mode, FocusMode.pomodoro);
    });

    test('flowtime start stores plannedMin null', () async {
      final session = await controller.start(mode: FocusMode.flowtime);
      expect(session.plannedMin, isNull);
    });

    test('plannedMin outside 5-180 is rejected', () {
      expect(
        () => controller.start(mode: FocusMode.timer, plannedMin: 4),
        throwsArgumentError,
      );
      expect(
        () => controller.start(mode: FocusMode.timer, plannedMin: 181),
        throwsArgumentError,
      );
    });

    test('pause and resume persist through focus.active', () async {
      await controller.start(mode: FocusMode.timer, plannedMin: 25);
      advance(const Duration(minutes: 5));

      final paused = await controller.pause();
      expect(paused!.pausedAt, isNotNull);
      expect((await repo.getActiveSession())!.pausedAt, isNotNull);

      advance(const Duration(minutes: 10));
      final resumed = await controller.resume();
      expect(resumed!.pausedAt, isNull);
      expect(resumed.pausedTotalMs, const Duration(minutes: 10).inMilliseconds);
    });

    test('starting while a session runs stops the old one first', () async {
      await controller.start(mode: FocusMode.timer, plannedMin: 25);
      advance(const Duration(minutes: 10));

      await controller.start(mode: FocusMode.flowtime);

      final all = await rows();
      expect(all, hasLength(1));
      expect(all.single.mode, 'timer');
      expect(all.single.completed, 0);
      expect((await repo.getActiveSession())!.mode, FocusMode.flowtime);
    });
  });

  group('sync', () {
    test('timer completion writes one row and clears the session', () async {
      await controller.start(mode: FocusMode.timer, plannedMin: 25);
      advance(const Duration(minutes: 25));

      final result = await controller.sync();
      expect(result, isNull);

      final all = await rows();
      expect(all, hasLength(1));
      expect(all.single.completed, 1);
      expect(all.single.endedAt! - all.single.startedAt,
          const Duration(minutes: 25).inMilliseconds);
      expect(await repo.getActiveSession(), isNull);
    });

    test('sync is a no-op while the block is still running', () async {
      await controller.start(mode: FocusMode.timer, plannedMin: 25);
      advance(const Duration(minutes: 10));

      final active = await controller.sync();
      expect(active, isNotNull);
      expect(await rows(), isEmpty);
    });

    test('pomodoro saves one row per focus block across 4 rounds, '
        'breaks are never saved', () async {
      await controller.start(mode: FocusMode.pomodoro);

      // 4 x (25 focus + 5 break) minus the trailing break = 115 minutes.
      for (var i = 0; i < 23; i++) {
        advance(const Duration(minutes: 5));
        await controller.sync();
      }

      expect(await repo.getActiveSession(), isNull);
      final all = await rows();
      expect(all, hasLength(4));
      for (final row in all) {
        expect(row.mode, 'pomodoro');
        expect(row.plannedMin, 25);
        expect(row.completed, 1);
        expect(row.endedAt! - row.startedAt,
            const Duration(minutes: 25).inMilliseconds);
      }
    });

    test('pomodoro stopped during a break writes no row', () async {
      await controller.start(mode: FocusMode.pomodoro);
      advance(const Duration(minutes: 25));
      await controller.sync(); // focus 1 done -> break
      expect((await repo.getActiveSession())!.phase, FocusPhase.breakTime);

      advance(const Duration(minutes: 2));
      await controller.stop();

      // Only the completed focus block was saved — the break is not a row.
      final all = await rows();
      expect(all, hasLength(1));
      expect(all.single.mode, 'pomodoro');
      expect(await repo.getActiveSession(), isNull);
    });

    test('pomodoro stopped during a focus block records that block', () async {
      await controller.start(mode: FocusMode.pomodoro);
      advance(const Duration(minutes: 25));
      await controller.sync(); // -> break (round 2)
      advance(const Duration(minutes: 5));
      await controller.sync(); // break done -> focus round 2
      advance(const Duration(minutes: 10));

      await controller.stop();

      final all = await rows();
      expect(all, hasLength(2)); // round 1 (completed) + round 2 partial
      expect(all[1].completed, 0);
      expect(all[1].endedAt! - all[1].startedAt,
          const Duration(minutes: 10).inMilliseconds);
    });

    test('flowtime never auto-finishes; stop writes completed at >= 1 min',
        () async {
      await controller.start(mode: FocusMode.flowtime);
      advance(const Duration(minutes: 30));

      // sync must not end a flowtime session.
      expect(await controller.sync(), isNotNull);
      expect(await rows(), isEmpty);

      await controller.stop();
      final all = await rows();
      expect(all, hasLength(1));
      expect(all.single.mode, 'flowtime');
      expect(all.single.plannedMin, isNull);
      expect(all.single.completed, 1);
    });

    test('flowtime stopped under 1 minute is not completed', () async {
      await controller.start(mode: FocusMode.flowtime);
      advance(const Duration(seconds: 59));
      await controller.stop();

      final all = await rows();
      expect(all.single.completed, 0);
    });
  });
}
