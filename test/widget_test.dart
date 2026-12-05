import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/main.dart';
import 'package:kriskontroller/ui/instruments.dart';
import 'package:kriskontroller/ui/style.dart';

import 'fakes.dart';

void main() {
  Future<RemoteController> app(
    WidgetTester t, {
    Map? seed,
    Size size = const Size(390, 844),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = RemoteController(
      VirtualProvider(),
      LocalMemory(seed ?? {'reduced': true}),
    );
    addTearDown(c.dispose);
    await t.pumpWidget(KrisKontrollerApp(controller: c));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    return c;
  }

  Future<void> hit(WidgetTester t, String label) async {
    final matches = find.byWidgetPredicate(
      (w) => w is Press && w.label == label,
    );
    expect(matches, findsWidgets, reason: 'Could not reach "$label"');
    final item = matches.last;
    await t.ensureVisible(item);
    await t.pump();
    await t.tap(item);
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await t.pump();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 4));
  }

  testWidgets(
    'first launch → demo → remote, gestures, channel entry, streaming, voice, sources and keyboard',
    (t) async {
      final c = await app(t);
      expect(
        find.descendant(
          of: find.byType(FittedBox),
          matching: find.text('KrisKontroller'),
        ),
        findsOneWidget,
      );
      expect(find.text('Try offline demo'), findsOneWidget);
      await hit(t, 'Try offline demo');
      expect(find.text('Living Room'), findsOneWidget);
      expect(find.byType(Dial), findsOneWidget);
      await hit(t, 'Volume up');
      expect(c.volume, 19);
      await hit(t, 'Touchpad');
      final pad = find.byType(TouchSurface);
      await t.drag(pad, const Offset(-100, 0));
      await t.pump();
      expect(c.last, 'Left');
      await hit(t, 'Back to previous screen');
      await hit(t, 'Keypad');
      await hit(t, '2');
      await hit(t, '5');
      expect(c.channel, 25);
      await hit(t, 'Remote tab');
      await hit(t, 'Inputs');
      await hit(t, 'HDMI 2, Demo input');
      expect(c.demoInput, 'HDMI 2');
      await hit(t, 'Remote tab');
      await hit(t, 'Keyboard');
      expect(find.text('Text field ready'), findsOneWidget);
      await hit(t, 'Remote tab');
      await hit(t, 'Voice');
      await hit(t, 'Go home');
      expect(c.last, 'Home');
      await hit(t, 'Apps tab');
      await hit(t, 'Launch Netflix');
      expect(c.demoActivity, 'Netflix');
      await hit(t, 'Edit shortcuts');
      await hit(t, 'Favorite Netflix');
      expect(c.starred.contains('Netflix'), false);
      expect(t.takeException(), isNull);
      await finish(t);
    },
  );
  testWidgets(
    'simulated discovery offers denial, approval, diagnostics and saved device editing',
    (t) async {
      final c = await app(
        t,
        seed: {'demo': true, 'onboarded': true, 'reduced': true},
      );
      await hit(t, 'Devices tab');
      await hit(t, 'Run demo discovery');
      await t.pump(const Duration(milliseconds: 800));
      await t.pump();
      await hit(t, 'Living Room, Demo television');
      await hit(t, 'Simulate denial');
      expect(c.isError, true);
      await hit(t, 'Simulate TV approval');
      await t.pump(const Duration(milliseconds: 760));
      await t.pump();
      await hit(t, 'Open remote');
      await hit(t, 'Devices tab');
      await hit(t, 'Rename television');
      await t.enterText(find.byType(EditableText), 'Cinema');
      await t.tap(find.text('Save'));
      await t.pump(const Duration(milliseconds: 450));
      await t.pump();
      expect(c.demoName, 'Cinema');
      await hit(
        t,
        'Connection diagnostics, Network, identity and control capabilities',
      );
      await hit(t, 'Run connection check');
      expect(c.notice, contains('completed'));
      expect(t.takeException(), isNull);
      await finish(t);
    },
  );
  testWidgets(
    'small iPhone, large text, multiple finishes, layout and reduced motion',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.45;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await app(
        t,
        size: const Size(320, 568),
        seed: {'demo': true, 'onboarded': true, 'reduced': true},
      );
      expect(find.byType(Dial), findsOneWidget);
      expect(t.takeException(), isNull);
      await hit(t, 'Studio tab');
      await hit(t, 'Customize theme');
      await hit(t, 'Arctic White');
      expect(c.theme, 5);
      await hit(t, 'Studio tab');
      await hit(t, 'Remote layout, Dashboard order and favorite keys');
      await hit(t, 'Apps first');
      expect(c.order, 1);
      await hit(t, 'Remove Back');
      expect(c.favorites.any((k) => k.label == 'Back'), false);
      await hit(t, 'Studio tab');
      await hit(t, 'App settings, Motion, haptics, reconnection and demo');
      expect(find.text('Reduced motion'), findsOneWidget);
      await hit(t, 'Remote tab');
      expect(t.takeException(), isNull);
      await finish(t);
    },
  );
}
