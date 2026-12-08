import 'package:flutter/material.dart';

import 'theme.dart';

/// The one primary action. Active: the icon's teal tile with the falling
/// arrow. Sending: the same tile with a spinner. Cannot act: a flat dim
/// slab, no gradient, no shadow, low-contrast text with the reason.
/// Home's Send and the full-screen text page draw the same button.
class SendButton extends StatelessWidget {
  const SendButton({
    super.key,
    required this.label,
    this.detail,
    this.pct,
    this.busy = false,
    this.onTap,
  });

  final String label;

  /// The second line: the file and its percentage, else the route.
  final String? detail;

  /// The file's percentage, for the bar under the label.
  final int? pct;
  final bool busy;

  /// Null when it cannot act.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onTap != null;
    final lit = enabled || busy;
    final detail = this.detail;
    final pct = this.pct;
    final dimFill = dark ? const Color(0xFF0E3138) : const Color(0xFFCBDADD);
    final dimInk = dark ? const Color(0xFF7FA8AE) : const Color(0xFF486066);
    final fg = lit ? Colors.white : dimInk;
    final radius = BorderRadius.circular(AdropTheme.rBig);
    return Semantics(
      button: true,
      enabled: enabled,
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: lit ? 62 : 52),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: lit ? AdropTheme.brandGradient : null,
          color: lit ? null : dimFill,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: AdropTheme.tealDeep.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (busy)
                        const Padding(
                          padding: EdgeInsets.all(7),
                          child: SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 3.5,
                              strokeCap: StrokeCap.round,
                              color: Colors.white,
                              backgroundColor: Color(0x44FFFFFF),
                            ),
                          ),
                        )
                      else
                        TrayGlyph(
                          size: lit ? 40 : 28,
                          color: fg,
                          stroke: 0.1,
                          shadow: enabled,
                        ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontWeight: lit ? FontWeight.w800 : FontWeight.w600,
                            fontSize: lit ? 17 : 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      key: const Key('send-detail'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xDDFFFFFF),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  if (pct != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                      child: LinearProgressIndicator(
                        key: const Key('send-progress'),
                        value: pct / 100,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                        color: Colors.white,
                        backgroundColor: const Color(0x44FFFFFF),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
