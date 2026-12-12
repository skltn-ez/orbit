import 'package:go_router/go_router.dart';

import '../app/shell.dart';
import '../features/focus/ui/focus_screen.dart';
import '../features/focus/ui/focus_stats_screen.dart';
import '../features/fuel/ui/fuel_screen.dart';
import '../features/fuel/ui/weight_screen.dart';
import '../features/habits/ui/habit_detail_screen.dart';
import '../features/habits/ui/habit_form_screen.dart';
import '../features/habits/ui/manage_habits_screen.dart';
import '../features/coach/ui/coach_screen.dart';
import '../features/coach/ui/coach_settings_screen.dart';
import '../features/insights/engine/insights_engine.dart'
    show InsightsPeriod;
import '../features/insights/ui/coach_context_screen.dart';
import '../features/insights/ui/insights_screen.dart';
import '../features/notes/ui/note_editor_screen.dart';
import '../features/notes/ui/notes_screen.dart';
import '../features/appearance/ui/appearance_screen.dart';
import '../features/plan/ui/plan_manage_screen.dart';
import '../features/plan/ui/plan_screen.dart';
import '../features/settings/ui/about_screen.dart';
import '../features/settings/ui/preferences_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/today/ui/today_screen.dart';
import '../features/wallet/ui/wallet_manage_screen.dart';
import '../features/wallet/ui/wallet_screen.dart';
import '../core/motion/orbit_page_transition.dart';
import '../core/widgets/nav_bar.dart';

/// App router. The five tabs live in a [StatefulShellRoute] so each keeps
/// its own navigation state; Settings and About are pushed on top.
///
/// Tab branches stay plain builders (instant switching). Every pushed screen
/// uses [orbitPage] so the whole app shares one fade + 8 px lift.
GoRouter buildOrbitRouter() => GoRouter(
  initialLocation: '/${OrbitTab.today.name}',
  routes: [
    StatefulShellRoute(
      navigatorContainerBuilder: OrbitShell.branchContainer,
      builder: (context, state, navigationShell) =>
          OrbitShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/today',
              builder: (context, state) => const TodayScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/plan',
              builder: (context, state) => const PlanScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/fuel',
              builder: (context, state) => const FuelScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/wallet',
              builder: (context, state) => const WalletScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          preload: true,
          routes: [
            GoRoute(
              path: '/insights',
              builder: (context, state) => const InsightsScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/focus',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const FocusScreen(),
      ),
    ),
    GoRoute(
      path: '/notes',
      pageBuilder: (context, state) {
        final habit = state.uri.queryParameters['habit'];
        return orbitPage(
          key: state.pageKey,
          name: state.name,
          child: NotesScreen(habitId: habit == null ? null : int.tryParse(habit)),
        );
      },
    ),
    GoRoute(
      path: '/notes/new',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const NoteEditorScreen(),
      ),
    ),
    GoRoute(
      path: '/notes/:id',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: NoteEditorScreen(
          noteId: int.parse(state.pathParameters['id']!),
        ),
      ),
    ),
    GoRoute(
      path: '/plan/manage',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const PlanManageScreen(),
      ),
    ),
    GoRoute(
      path: '/habit/new',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const HabitFormScreen(),
      ),
    ),
    GoRoute(
      path: '/habits/manage',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const ManageHabitsScreen(),
      ),
    ),
    GoRoute(
      path: '/habit/:id/edit',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: HabitFormScreen(
          habitId: int.parse(state.pathParameters['id']!),
        ),
      ),
    ),
    GoRoute(
      path: '/habit/:id',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: HabitDetailScreen(
          habitId: int.parse(state.pathParameters['id']!),
        ),
      ),
    ),
    GoRoute(
      path: '/focus/stats',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const FocusStatsScreen(),
      ),
    ),
    GoRoute(
      path: '/fuel/weight',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const WeightScreen(),
      ),
    ),
    GoRoute(
      path: '/wallet/manage',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const WalletManageScreen(),
      ),
    ),
    GoRoute(
      path: '/insights/coach-context',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: CoachContextScreen(
          period: state.extra is InsightsPeriod
              ? state.extra! as InsightsPeriod
              : null,
        ),
      ),
    ),
    GoRoute(
      path: '/insights/coach',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const CoachScreen(),
      ),
    ),
    GoRoute(
      path: '/settings',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const SettingsScreen(),
      ),
    ),
    GoRoute(
      path: '/settings/appearance',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const AppearanceScreen(),
      ),
    ),
    GoRoute(
      path: '/settings/preferences',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const PreferencesScreen(),
      ),
    ),
    GoRoute(
      path: '/settings/coach',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const CoachSettingsScreen(),
      ),
    ),
    GoRoute(
      path: '/about',
      pageBuilder: (context, state) => orbitPage(
        key: state.pageKey,
        name: state.name,
        child: const AboutScreen(),
      ),
    ),
  ],
);

/// Shared router instance used by the app.
final GoRouter orbitRouter = buildOrbitRouter();
