import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/main.dart';
import 'package:kriskontroller/ui/ignition.dart';
import 'package:kriskontroller/ui/style.dart';

import 'fakes.dart';

void main() {
  Future<RemoteController> start(
    WidgetTester t, {
    bool systemReduced = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    t.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: systemReduced);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final c = RemoteController(
      VirtualProvider(),
      LocalMemory({'demo': true, 'onboarded': true}),
    );
    addTearDown(c.dispose);
    await t.pumpWidget(KrisKontrollerApp(controller: c));
    await t.pump();
    return c;
  }

  Future<void> action(WidgetTester t, String partial) async {
    final item = find
        .byWidgetPredicate((w) => w is Press && w.label.startsWith(partial))
        .last;
    await t.ensureVisible(item);
    await t.pump();
    await t.tap(item);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
  }

  testWidgets(
    'cold launch, skippable film, genuine foreground, in-app navigation and explicit replay',
    (t) async {
      final c = await start(t);
      expect(c.hydrated, true);
      expect(c.motionName, 'Cinematic');
      expect(find.byType(Ignition), findsOneWidget);
      await t.pump(const Duration(milliseconds: 2250));
      expect(
        find.descendant(
          of: find.byType(Ignition),
          matching: find.text('KrisKontroller'),
        ),
        findsOneWidget,
      );
      expect(find.text('by Kris'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 850));
      await t.pump();
      expect(find.byType(Ignition), findsNothing);
      await action(t, 'Studio tab');
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(find.byType(Ignition), findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump();
      expect(c.backgrounded, true);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      expect(find.byType(Ignition), findsOneWidget);
      await t.tapAt(const Offset(165, 330));
      await t.pump();
      await t.pump();
      expect(find.byType(Ignition), findsNothing);
      await action(t, 'App settings,');
      await action(t, 'Replay startup');
      expect(find.byType(Ignition), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 4));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'system accessibility shortens the film and both demo manufacturers pair offline',
    (t) async {
      final c = await start(t, systemReduced: true);
      await t.pump(const Duration(milliseconds: 300));
      await t.pump();
      expect(find.byType(Ignition), findsNothing);
      await action(t, 'Devices tab');
      await action(t, 'Run demo discovery');
      await t.pump(const Duration(milliseconds: 700));
      await t.pump();
      await action(t, 'Filter Vizio');
      expect(find.text('Living Room'), findsNothing);
      await action(t, 'Screening Room, Demo television');
      await action(t, 'Request demo PIN');
      for (final n in ['1', '1', '1', '1']) {
        await action(t, 'PIN ' + n);
      }
      expect(find.textContaining('Demo PIN rejected'), findsOneWidget);
      await action(t, 'Cancel');
      await action(t, 'Request demo PIN');
      for (final n in ['2', '4', '6', '8']) {
        await action(t, 'PIN ' + n);
      }
      await t.pump(const Duration(milliseconds: 950));
      await t.pump();
      await t.pump(const Duration(milliseconds: 1250));
      await t.pump();
      expect(c.shown.brand, 'Vizio');
      expect(c.apps.length, 4);
      expect((c.device as LocalMemory).browseCalls, 0);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 4));
      expect(t.takeException(), isNull);
    },
  );
}
