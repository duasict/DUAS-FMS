import 'package:duas_fms_mobile/core/module_id.dart';
import 'package:duas_fms_mobile/integration/app_modules.dart';
import 'package:duas_fms_mobile/integration/module_gate.dart';
import 'package:duas_fms_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fixtures.dart';
import '../support/test_opener.dart';

void main() {
  late TestOpener opener;
  late AppModules app;

  /// Starts the app with [broken] files failing to open.
  Future<void> start(WidgetTester tester, Set<String> broken) async {
    await tester.runAsync(() async {
      opener = await TestOpener.create();
      opener.broken.addAll(broken);
      app = buildModules(opener)..install();
      await app.open();
    });
  }

  tearDown(() async {
    await app.close();
    await opener.dispose();
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        // Not AppTheme, which downloads its fonts.
        theme: ThemeData(extensions: const [AppColorScheme.light]),
        home: child,
      ));

  Future<void> tapAndWait(WidgetTester tester, String label) async {
    // Outside the fake clock, because recovering a module does real file work.
    await tester.runAsync(() async {
      await tester.tap(find.text(label).last);
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  const planning =
      ModuleGate(module: ModuleId.planning, child: Text('planning screen'));
  const flight =
      ModuleGate(module: ModuleId.flight, child: Text('flight screen'));

  testWidgets('only the broken module is blocked, and it can be retried',
      (tester) async {
    await start(tester, {'fms_planning.db'});

    await pump(tester, flight);
    expect(find.text('flight screen'), findsOneWidget);

    await pump(tester, planning);
    expect(find.text('Flight Planning is grounded!'), findsOneWidget);
    expect(find.text('planning screen'), findsNothing);

    await tapAndWait(tester, 'Try again');
    expect(find.textContaining('still grounded'), findsOneWidget);

    opener.broken.clear();
    await tapAndWait(tester, 'Try again');
    expect(find.text('planning screen'), findsOneWidget);
  });

  testWidgets('starting fresh asks first', (tester) async {
    await start(tester, {'fms_planning.db'});
    await pump(tester, planning);
    opener.broken.clear();

    await tapAndWait(tester, 'Start fresh');
    expect(find.text('Start Flight Planning fresh?'), findsOneWidget);
    await tapAndWait(tester, 'Not now');
    expect(find.text('planning screen'), findsNothing);

    await tapAndWait(tester, 'Start fresh');
    await tapAndWait(tester, 'Start fresh');
    expect(find.text('planning screen'), findsOneWidget);
  });

  testWidgets('the banner names what is missing and nothing else',
      (tester) async {
    await start(tester, {'fms_maintenance.db'});
    var recovered = false;
    await pump(
        tester,
        Scaffold(
            body: ModuleStatusBanner(onRecovered: () => recovered = true)));
    expect(find.text('Maintenance is unavailable'), findsOneWidget);
    expect(find.textContaining('is unavailable'), findsOneWidget);

    await tapAndWait(tester, 'Fix');
    opener.broken.clear();
    await tapAndWait(tester, 'Try again');
    expect(find.textContaining('is unavailable'), findsNothing);
    expect(recovered, isTrue);
  });
}
