import 'package:adrop_app/ui/text_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Opens a TextPage over a blank page. Its Send button is a stand-in that
  /// shows [label]'s value and closes the page.
  Future<void> open(
    WidgetTester t,
    TextEditingController c, {
    ValueNotifier<String>? label,
  }) async {
    final l = label ?? ValueNotifier('Send text → pc');
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => TextPage(
                  controller: c,
                  hint: 'Text to send',
                  changes: l,
                  sendButton: (page) => TextButton(
                    onPressed: () => Navigator.pop(page),
                    child: Text(l.value),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  testWidgets('the page edits the same text, and Back keeps it', (t) async {
    final c = TextEditingController(text: 'first line');
    await open(t, c);
    expect(find.text('first line'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'first line\nsecond line');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(c.text, 'first line\nsecond line');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('the Send button is redrawn as Home changes', (t) async {
    final label = ValueNotifier('Send text → pc');
    await open(t, TextEditingController(text: 'hi'), label: label);
    label.value = 'Sending text to pc…';
    await t.pump();
    expect(find.text('Sending text to pc…'), findsOneWidget);
    await t.tap(find.text('Sending text to pc…'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('Preview draws Markdown and Edit goes back to the text', (
    t,
  ) async {
    final c = TextEditingController(text: '# Title\n\n- **bold** item');
    await open(t, c);
    await t.tap(find.byKey(const Key('markdown-preview')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.byKey(const Key('markdown-body')), findsOneWidget);
    // Drawn: no "#" or "**" left in what is shown.
    expect(find.textContaining('Title', findRichText: true), findsWidgets);
    expect(find.textContaining('**', findRichText: true), findsNothing);
    expect(find.textContaining('# ', findRichText: true), findsNothing);
    await t.tap(find.byKey(const Key('markdown-preview')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(c.text, '# Title\n\n- **bold** item');
  });

  testWidgets('Preview of empty text says there is nothing yet', (t) async {
    await open(t, TextEditingController());
    await t.tap(find.byKey(const Key('markdown-preview')));
    await t.pumpAndSettle();
    expect(find.text('Nothing to preview yet'), findsOneWidget);
  });
}
