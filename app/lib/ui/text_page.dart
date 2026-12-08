import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// The Clipboard field on a whole page, for text too long for the field on
/// Home. It edits Home's own [controller], so nothing is copied back and
/// nothing is lost on Back. Its Send is Home's own button, drawn by
/// [sendButton] and redrawn on [changes], so it shows the send's progress.
class TextPage extends StatelessWidget {
  const TextPage({
    super.key,
    required this.controller,
    required this.hint,
    required this.changes,
    required this.sendButton,
  });

  final TextEditingController controller;
  final String hint;

  /// Ticks whenever what [sendButton] draws may have changed.
  final Listenable changes;

  /// Home's Send button; given this page's context, to close it.
  final Widget Function(BuildContext page) sendButton;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AdropBar(title: l.clipboard),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(hintText: hint),
                ),
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: Listenable.merge([controller, changes]),
                builder: (_, _) => sendButton(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
