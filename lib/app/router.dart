import 'package:go_router/go_router.dart';

import '../app/shell.dart';
import '../features/fuel/ui/fuel_screen.dart';
import '../features/insights/ui/insights_screen.dart';
import '../features/plan/ui/plan_screen.dart';
import '../features/settings/ui/about_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/today/ui/today_screen.dart';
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
      path: '/settings',
      builder: (context, state) => const SettingsScreen(),
    ),
    GoRoute(
      path: '/about',
      builder: (context, state) => const AboutScreen(),
    ),
  ],
);

/// Shared router instance used by the app.
final GoRouter orbitRouter = buildOrbitRouter();
