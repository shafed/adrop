import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adrop_app/ui/theme.dart';

/// The first page's bar never has a Back button: not while another page is
/// pushed over it, and not while that page animates away (owner 2026-12-07:
/// a Back arrow showed top left on Home on the way back from Settings).
/// Home rebuilds then (events, the refresh after a page closes), which is
/// what the notifier stands for.
void main() {
  final tick = ValueNotifier(0);

  Widget home() => ValueListenableBuilder<int>(
    valueListenable: tick,
    builder: (_, n, _) => Scaffold(
      appBar: AdropBar(title: 'Home $n'),
      body: const SizedBox.shrink(),
    ),
  );

  Finder homeBack() => find.descendant(
    of: find.ancestor(
      of: find.textContaining('Home'),
      matching: find.byType(AdropBar),
    ),
    matching: find.byTooltip('Back'),
  );

  testWidgets('Home has no Back while a page is over it or leaving', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: home()));
    expect(homeBack(), findsNothing);

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          appBar: AdropBar(title: 'Settings'),
          body: SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Settings'),
          matching: find.byType(AdropBar),
        ),
        matching: find.byTooltip('Back'),
      ),
      findsOneWidget,
    );

    tick.value++; // Home rebuilds under Settings
    await tester.pump();
    expect(find.byTooltip('Back', skipOffstage: false), findsOneWidget);

    nav.pop();
    await tester.pump();
    tick.value++; // and again while Settings animates away
    await tester.pump(const Duration(milliseconds: 100));
    expect(homeBack(), findsNothing);
    // Settings keeps its own Back while it slides away: no jump of its title.
    expect(find.byTooltip('Back', skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
    expect(homeBack(), findsNothing);
  });
}
