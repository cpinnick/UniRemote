import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/main.dart';
import 'package:kriskontroller/ui/soundstage.dart';
import 'package:kriskontroller/ui/style.dart';

import 'fakes.dart';

void main() {
  testWidgets(
    'compact reduced-motion soundstage, device settings and room navigation',
    (t) async {
      t.view.physicalSize = const Size(340, 720);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = RemoteController(
        VirtualProvider(),
        LocalMemory({'demo': true, 'onboarded': true, 'reduced': true}),
      );
      addTearDown(c.dispose);
      await t.pumpWidget(KrisKontrollerApp(controller: c));
      await t.pump();
      await t.pump(const Duration(seconds: 4));
      await t.pump();
      Future<void> hit(String label) async {
        final f = find
            .byWidgetPredicate((w) => w is Press && w.label == label)
            .last;
        await t.ensureVisible(f);
        await t.tap(f);
        await t.pump();
        await t.pump(const Duration(seconds: 1));
      }

      await hit('Audio tab');
      expect(find.byType(Soundstage), findsOneWidget);
      expect(t.binding.hasScheduledFrame, false);
      await hit('Louder');
      expect(c.audioValues['volume']!.value, 19);
      await hit('Advanced audio');
      expect(find.text('Subwoofer'), findsOneWidget);
      await hit('Home Theater');
      await hit('Screening Room');
      expect(find.text('Volume destination'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 4));
    },
  );
}
