import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/ui/home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test.dart';

class QueuedFake extends HomeFake {
  @override
  Future<List<QueueItem>> queue() async => [QueueItem('1', 'pc', 'x', 'r', 1)];
}

/// A phone with something queued has every bar action: Queue, Pair, Devices,
/// Share, Settings. The logo shrinks so that they fit.
void main() {
  for (final w in [320.0, 360.0, 393.0]) {
    testWidgets('the bar fits $w px with the queue action', (t) async {
      t.view.physicalSize = Size(w, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: HomePage(backend: QueuedFake())));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 10));
    });
  }
}
