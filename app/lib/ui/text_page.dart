import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../l10n/l10n.dart';
import 'theme.dart';

/// The Clipboard field on a whole page, for text too long for the field on
/// Home. It edits Home's own [controller], so nothing is copied back and
/// nothing is lost on Back. Its Send is Home's own button, drawn by
/// [sendButton] and redrawn on [changes], so it shows the send's progress.
/// Preview shows the text as Markdown; what is sent stays the raw text.
class TextPage extends StatefulWidget {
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
  State<TextPage> createState() => _TextPageState();
}

class _TextPageState extends State<TextPage> {
  bool _preview = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final controller = widget.controller;
    return Scaffold(
      appBar: AdropBar(
        title: l.clipboard,
        actions: [
          TextButton.icon(
            key: const Key('markdown-preview'),
            onPressed: () => setState(() => _preview = !_preview),
            icon: Icon(
              _preview ? Icons.edit_outlined : Icons.visibility_outlined,
            ),
            label: Text(_preview ? l.edit : l.preview),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 40),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _preview
                    ? _previewBox(context)
                    : TextField(
                        controller: controller,
                        autofocus: true,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(hintText: widget.hint),
                      ),
              ),
              const SizedBox(height: 12),
              ListenableBuilder(
                listenable: Listenable.merge([controller, widget.changes]),
                builder: (_, _) => widget.sendButton(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The text drawn as Markdown, in the field's own frame.
  Widget _previewBox(BuildContext context) {
    final text = widget.controller.text;
    return InputDecorator(
      expands: true,
      isEmpty: text.trim().isEmpty,
      decoration: InputDecoration(
        hintText: context.l10n.nothingToPreview,
        contentPadding: EdgeInsets.zero,
      ),
      child: text.trim().isEmpty
          ? const SizedBox.shrink()
          : Markdown(
              key: const Key('markdown-body'),
              data: text,
              selectable: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
    );
  }
}
