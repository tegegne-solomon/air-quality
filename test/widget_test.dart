import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:air_quality_monitor/app/app.dart';
import 'package:air_quality_monitor/app/router.dart';
import 'package:air_quality_monitor/core/providers.dart';
import 'package:air_quality_monitor/features/alerts/presentation/viewmodels/alerts_viewmodel.dart';
import 'package:air_quality_monitor/features/analysis/presentation/viewmodels/analysis_viewmodel.dart';
import 'package:air_quality_monitor/features/history/presentation/viewmodels/history_viewmodel.dart';
import 'package:air_quality_monitor/features/overview/presentation/viewmodels/overview_viewmodel.dart';
import 'package:air_quality_monitor/repositories/air_quality_repository.dart';

Future<void> _pumpApp(WidgetTester tester, {bool useMock = false}) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        airQualityRepositoryProvider.overrideWithValue(
          MockAirQualityRepository(),
        ),
        useMockProvider.overrideWithValue(useMock),
      ],
      child: const MyApp(),
    ),
  );
  // Let the mock repository's simulated network delays resolve.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'App shell renders overview with stations, stats and navigation',
    (tester) async {
      await _pumpApp(tester);

      expect(find.text('Air quality overview'), findsOneWidget);
      expect(find.text('Merkato'), findsWidgets);
      expect(find.text('AASTU'), findsWidgets);

      // Navigation rail destinations on wide screens.
      for (final label in [
        'Overview',
        'Compare',
        'History',
        'Alerts',
        'Locations',
        'Analysis',
        'About',
      ]) {
        expect(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: 'rail destination "$label"',
        );
      }

      final state = _container(tester).read(overviewViewModelProvider);
      expect(state.locations.length, 5);
      expect(state.readings.length, 5);
      expect(state.sparklines.values.every((list) => list.isNotEmpty), true);
    },
  );

  testWidgets('Mock banner appears when mock mode is enabled', (tester) async {
    await _pumpApp(tester, useMock: true);
    expect(find.textContaining('Mock data mode active'), findsOneWidget);
  });

  testWidgets('Navigation rail switches between history, alerts and analysis', (
    tester,
  ) async {
    await _pumpApp(tester);

    await tester.tap(find.text('History'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('History & analytics'), findsOneWidget);
    expect(
      _container(tester).read(historyViewModelProvider).readings,
      isNotEmpty,
    );

    await tester.tap(find.text('Alerts'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Alerts & sensor events'), findsOneWidget);
    expect(_container(tester).read(alertsViewModelProvider).alerts, isNotEmpty);

    await tester.tap(find.text('Analysis'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('AI analysis'), findsOneWidget);
    expect(
      _container(tester).read(analysisViewModelProvider).locations.length,
      5,
    );

    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('About & methodology'), findsOneWidget);
  });

  testWidgets(
    'Query parameters preselect history, alerts and analysis locations',
    (tester) async {
      await _pumpApp(tester);
      final container = _container(tester);
      final router = container.read(routerProvider);

      router.go('/history?location_id=aastu');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(container.read(historyViewModelProvider).locationId, 'aastu');
      expect(container.read(historyViewModelProvider).readings, isNotEmpty);

      router.go('/alerts?location_id=aastu');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(container.read(alertsViewModelProvider).locationId, 'aastu');
      expect(container.read(alertsViewModelProvider).alerts.length, 2);

      router.go('/analysis?location_ids=aastu');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(container.read(analysisViewModelProvider).selectedLocationIds, [
        'aastu',
      ]);
    },
  );

  testWidgets('Analysis screen generates a report using the repository', (
    tester,
  ) async {
    await _pumpApp(tester);
    final container = _container(tester);
    final router = container.read(routerProvider);

    router.go('/analysis?location_ids=merkato');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Generate analysis').last);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Interpretation report'), findsOneWidget);
    expect(find.textContaining('MERKATO'), findsWidgets);
    expect(container.read(analysisViewModelProvider).analysis, isNotNull);
  });

  testWidgets('Compare screen loads series through the repository', (
    tester,
  ) async {
    await _pumpApp(tester);
    final container = _container(tester);
    container.read(routerProvider).go('/compare');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(find.text('Compare locations'), findsOneWidget);
    expect(find.text('Merkato'), findsWidgets);
    expect(find.text('AASTU'), findsWidgets);
  });
}
