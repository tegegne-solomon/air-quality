import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants.dart';
import '../core/providers.dart';
import '../features/about/presentation/views/about_view.dart';
import '../features/alerts/presentation/views/alerts_view.dart';
import '../features/analysis/presentation/views/analysis_view.dart';
import '../features/compare/presentation/views/compare_view.dart';
import '../features/history/presentation/views/history_view.dart';
import '../features/locations/presentation/views/locations_view.dart';
import '../features/overview/presentation/views/overview_view.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      ShellRoute(
        builder: (context, state, child) {
          return AppScaffold(currentPath: state.uri.path, child: child);
        },
        routes: [
          GoRoute(path: '/', builder: (context, state) => const OverviewView()),
          GoRoute(path: '/compare', builder: (context, state) => const CompareView()),
          GoRoute(path: '/history', builder: (context, state) => const HistoryView()),
          GoRoute(path: '/alerts', builder: (context, state) => const AlertsView()),
          GoRoute(path: '/locations', builder: (context, state) => const LocationsView()),
          GoRoute(path: '/analysis', builder: (context, state) => const AnalysisView()),
          GoRoute(path: '/about', builder: (context, state) => const AboutView()),
        ],
      ),
    ],
  );
});

class _Destination {
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _Destination(this.path, this.label, this.icon, this.selectedIcon);
}

const _destinations = <_Destination>[
  _Destination('/', 'Overview', Icons.dashboard_outlined, Icons.dashboard_rounded),
  _Destination('/compare', 'Compare', Icons.compare_arrows_outlined, Icons.compare_arrows_rounded),
  _Destination('/history', 'History', Icons.show_chart_outlined, Icons.show_chart_rounded),
  _Destination('/alerts', 'Alerts', Icons.notifications_outlined, Icons.notifications_rounded),
  _Destination('/locations', 'Locations', Icons.place_outlined, Icons.place_rounded),
  _Destination('/analysis', 'Analysis', Icons.auto_awesome_outlined, Icons.auto_awesome_rounded),
  _Destination('/about', 'About', Icons.info_outline_rounded, Icons.info_rounded),
];

class AppScaffold extends ConsumerWidget {
  final Widget child;
  final String currentPath;

  const AppScaffold({super.key, required this.child, required this.currentPath});

  int _currentIndex(String path) {
    if (path == '/') return 0;
    for (var i = 1; i < _destinations.length; i++) {
      if (path == _destinations[i].path || path.startsWith('${_destinations[i].path}/')) {
        return i;
      }
    }
    return 0;
  }

  void _go(BuildContext context, int index) {
    context.go(_destinations[index].path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useMock = ref.watch(useMockProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isWide = MediaQuery.of(context).size.width >= 900;
    final currentIndex = _currentIndex(currentPath);
    final current = _destinations[currentIndex];

    final logo = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(Icons.air_rounded, size: 18, color: scheme.primary),
    );

    final themeButton = IconButton(
      tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 20,
      ),
      onPressed: () => ref.read(themeModeProvider.notifier).toggleTheme(context),
    );

    final dividerColor = theme.dividerTheme.color ?? const Color(0xFFE2E8F0);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        title: Row(
          children: [
            logo,
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppConstants.appName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                      letterSpacing: -0.1,
                    ),
                  ),
                  Text(
                    current.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface.withValues(alpha: 0.58),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!isWide) themeButton,
          const SizedBox(width: 6),
        ],
      ),
      drawer: isWide
          ? null
          : NavigationDrawer(
              selectedIndex: currentIndex,
              onDestinationSelected: (index) {
                Navigator.pop(context);
                _go(context, index);
              },
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
                  child: Row(
                    children: [
                      logo,
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          AppConstants.appName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final d in _destinations)
                  NavigationDrawerDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                  ),
                const SizedBox(height: 12),
                Divider(color: dividerColor),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 12, 28, 16),
                  child: Text(
                    'Integrated IoT air-quality monitoring · Addis Ababa',
                    style: TextStyle(fontSize: 11.5, color: scheme.onSurface.withValues(alpha: 0.55), height: 1.4),
                  ),
                ),
              ],
            ),
      body: Column(
        children: [
          if (useMock)
            Container(
              width: double.infinity,
              color: scheme.tertiaryContainer,
              padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 16),
              child: Text(
                'Mock data mode active — build without USE_MOCK and start the Worker API for live readings.',
                style: TextStyle(
                  color: scheme.onTertiaryContainer,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: Row(
              children: [
                if (isWide)
                  NavigationRail(
                    selectedIndex: currentIndex,
                    onDestinationSelected: (index) => _go(context, index),
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 6),
                      child: Tooltip(
                        message: 'Ethiopia Air Quality Monitor',
                        child: logo,
                      ),
                    ),
                    destinations: [
                      for (final d in _destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: Text(d.label),
                        ),
                    ],
                    trailing: Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: themeButton,
                        ),
                      ),
                    ),
                  ),
                if (isWide) VerticalDivider(width: 1, thickness: 1, color: dividerColor),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
