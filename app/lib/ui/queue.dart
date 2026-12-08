import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/models.dart';
import '../l10n/l10n.dart';
import 'theme.dart';

/// Sends waiting for a channel to their device, and why.
class QueuePage extends StatefulWidget {
  const QueuePage({super.key, required this.backend});

  final Backend backend;

  @override
  State<QueuePage> createState() => _QueuePageState();
}

class _QueuePageState extends State<QueuePage> {
  List<QueueItem> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final q = await widget.backend.queue();
    if (mounted) setState(() => _items = q);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AdropBar(title: context.l10n.waitingToSend),
    body: PageBody(
      main: [
        if (_items.isEmpty)
          Panel(
            role: PanelRole.self,
            child: Row(
              children: [
                TrayGlyph(
                  size: 56,
                  color: AdropTheme.tealBrand.withValues(alpha: 0.8),
                  stroke: 0.1,
                ),
                const SizedBox(width: 10),
                Text(context.l10n.nothingWaiting),
              ],
            ),
          ),
        for (final q in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.queuedTo(q.what, q.peer),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${q.reason}\n${context.l10n.tries(q.tries)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.drop,
                    icon: const BrandIcon(BrandKind.close),
                    onPressed: () async {
                      await widget.backend.unqueue(q.id);
                      _load();
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
