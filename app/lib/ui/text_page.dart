import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// The Clipboard field on a whole page, for text too long for the field on
/// Home. It edits Home's own [controller], so nothing is copied back and
/// nothing is lost on Back. Send closes the page with `true`; Home sends.
class TextPage extends StatelessWidget {
  const TextPage({
    super.key,
    required this.controller,
    required this.hint,
    required this.canSend,
    required this.sendLabel,
  });

  final TextEditingController controller;
  final String hint;

  /// Read again on every edit: the text decides whether Send can act.
  final bool Function() canSend;
  final String Function() sendLabel;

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
                listenable: controller,
                builder: (context, _) {
                  final can = canSend();
                  return FilledButton(
                    onPressed: can
                        ? () => Navigator.of(context).pop(true)
                        : null,
                    child: Text(sendLabel(), overflow: TextOverflow.ellipsis),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
