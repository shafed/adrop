import 'package:adrop_app/ui/text_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Opens a TextPage over a blank page; returns what it closed with.
  Future<List<Object?>> open(
    WidgetTester t,
    TextEditingController c, {
    bool emptyCanSend = false,
  }) async {
    final closed = <Object?>[];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              closed.add(
                await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TextPage(
                      controller: c,
                      hint: 'Text to send',
                      canSend: () => emptyCanSend || c.text.isNotEmpty,
                      sendLabel: () => 'Send text → pc',
                    ),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return closed;
  }

  FilledButton send(WidgetTester t) =>
      t.widget<FilledButton>(find.widgetContaining('Send text → pc'));

  testWidgets('the page edits the same text, and Back keeps it', (t) async {
    final c = TextEditingController(text: 'first line');
    final closed = await open(t, c);
    expect(find.text('first line'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'first line\nsecond line');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(c.text, 'first line\nsecond line');
    expect(closed, [null]);
  });

  testWidgets('Send acts only with something to send, and closes with true', (
    t,
  ) async {
    final c = TextEditingController();
    final closed = await open(t, c);
    expect(send(t).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump();
    expect(send(t).onPressed, isNotNull);
    await t.tap(find.text('Send text → pc'));
    await t.pumpAndSettle();
    expect(closed, [true]);
    expect(c.text, 'hello');
  });

  testWidgets('empty text can send where the PC sends its clipboard', (
    t,
  ) async {
    await open(t, TextEditingController(), emptyCanSend: true);
    expect(send(t).onPressed, isNotNull);
  });
}

extension on CommonFinders {
  Finder widgetContaining(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(FilledButton));
}
