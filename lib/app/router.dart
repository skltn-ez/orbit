import 'package:go_router/go_router.dart';

import '../app/shell.dart';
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
import '../features/plan/ui/plan_screen.dart';
import '../features/settings/ui/about_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/today/ui/today_screen.dart';
import '../features/wallet/ui/wallet_manage_screen.dart';
import '../features/wallet/ui/wallet_screen.dart';
import '../core/widgets/nav_bar.dart';

/// App router. The five tabs live in a [StatefulShellRoute] so each keeps
/// its own navigation state; Settings and About are pushed on top.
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
      path: '/habit/new',
      builder: (context, state) => const HabitFormScreen(),
    ),
    GoRoute(
      path: '/habits/manage',
      builder: (context, state) => const ManageHabitsScreen(),
    ),
    GoRoute(
      path: '/habit/:id/edit',
      builder: (context, state) =>
          HabitFormScreen(habitId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/habit/:id',
      builder: (context, state) =>
          HabitDetailScreen(habitId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/fuel/weight',
      builder: (context, state) => const WeightScreen(),
    ),
    GoRoute(
      path: '/wallet/manage',
      builder: (context, state) => const WalletManageScreen(),
    ),
    GoRoute(
      path: '/insights/coach-context',
      builder: (context, state) => CoachContextScreen(
        period: state.extra is InsightsPeriod
            ? state.extra! as InsightsPeriod
            : null,
      ),
    ),
    GoRoute(
      path: '/insights/coach',
      builder: (context, state) => const CoachScreen(),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/settings/coach',
      builder: (context, state) => const CoachSettingsScreen(),
    ),
    GoRoute(path: '/about', builder: (context, state) => const AboutScreen()),
  ],
);

/// Shared router instance used by the app.
final GoRouter orbitRouter = buildOrbitRouter();
