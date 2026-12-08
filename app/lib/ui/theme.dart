import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// Look taken from the app icon: a deep teal tile (vertical gradient, corner
/// about 22% of the side), a thick white download arrow with round ends
/// falling into a tray. Light surfaces carry a faint teal tint, ink is
/// near-black teal, white is used on teal.
class AdropTheme {
  static const tealTop = Color(0xFF1296A3); // icon gradient, top
  static const tealDeep = Color(0xFF00525E); // icon gradient, bottom
  static const tealBrand = Color(0xFF1296A3);

  /// Corner radii: 22% of a tile, scaled down for smaller things.
  static const rCard = 16.0;
  static const rButton = 14.0;
  static const rBig = 22.0;

  static const brandGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [tealTop, tealDeep],
  );

  static ThemeData build(Brightness b) {
    final dark = b == Brightness.dark;
    final bg = dark ? const Color(0xFF05242A) : const Color(0xFFE6F1F2);
    final surface = dark ? const Color(0xFF0B343B) : const Color(0xFFF7FBFB);
    final raised = dark ? const Color(0xFF114149) : Colors.white;
    // line: hairlines and dividers only. border: edges of controls, at
    // least 3:1 against the page (6F8A90 on E6F1F2 = 3.2, 4A8590 on 05242A = 4).
    final line = dark ? const Color(0xFF235A65) : const Color(0xFFBBD5D9);
    final border = dark ? const Color(0xFF4A8590) : const Color(0xFF6F8A90);
    final ink = dark ? const Color(0xFFE6F4F5) : const Color(0xFF0A2A30);
    final muted = dark ? const Color(0xFF9FC6CB) : const Color(0xFF3D5E64);
    final accentText = dark ? const Color(0xFF5CD0DB) : const Color(0xFF005F6B);
    final primary = dark ? const Color(0xFF3CC4D1) : const Color(0xFF006A78);
    final onPrimary = dark ? const Color(0xFF03242A) : Colors.white;
    final scheme = ColorScheme(
      brightness: b,
      primary: primary,
      onPrimary: onPrimary,
      secondary: tealBrand,
      onSecondary: Colors.white,
      error: dark ? const Color(0xFFFF9A8C) : const Color(0xFFB3261E),
      onError: dark ? const Color(0xFF2B0B07) : Colors.white,
      errorContainer: dark ? const Color(0xFF4A2622) : const Color(0xFFF6D9D5),
      onErrorContainer: dark
          ? const Color(0xFFFFDAD4)
          : const Color(0xFF410E0B),
      surface: bg,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: border,
      outlineVariant: line,
      surfaceContainerHighest: raised,
      surfaceContainerHigh: raised,
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      tertiary: accentText,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(rButton),
    );
    final base = ThemeData(
      brightness: b,
      colorScheme: scheme,
      useMaterial3: true,
    );
    final t = base.textTheme.apply(bodyColor: ink, displayColor: ink);
    return base.copyWith(
      scaffoldBackgroundColor: bg,
      dividerColor: line,
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      splashFactory: InkRipple.splashFactory,
      textTheme: t.copyWith(
        headlineSmall: t.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        titleLarge: t.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        titleMedium: t.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 16.5,
        ),
        bodyMedium: t.bodyMedium?.copyWith(fontSize: 14.5, height: 1.35),
        bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, color: muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: tealDeep,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardThemeData(
        color: raised,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rCard),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          disabledBackgroundColor: raised,
          disabledForegroundColor: muted.withValues(alpha: 0.7),
          minimumSize: const Size(0, 48),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accentText,
          disabledForegroundColor: muted,
          minimumSize: const Size(0, 48),
          side: BorderSide(color: border, width: 1.5),
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accentText,
          shape: shape,
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(shape: shape, foregroundColor: ink),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rButton),
          borderSide: BorderSide(color: border, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rButton),
          borderSide: BorderSide(color: border, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rButton),
          borderSide: BorderSide(color: dark ? primary : tealBrand, width: 2.5),
        ),
        hintStyle: TextStyle(color: muted),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rBig),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: tealDeep,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: shape,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith((s) => Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? (dark ? const Color(0xFF1296A3) : tealBrand)
              : border,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: dark ? primary : tealBrand,
        linearTrackColor: line,
        linearMinHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: Colors.white,
        textColor: tealDeep,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: tealDeep,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white),
      ),
    );
  }
}

/// 1000 px on a wide window, 560 otherwise: the bar and every page share it,
/// so the logo and the content start at the same x on every screen.
double pageMaxWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 900 ? 1000 : 560;

enum PanelRole { plain, selected, nearby, self }

/// Content column: centred, at most [maxWidth] wide.
class Column560 extends StatelessWidget {
  const Column560({
    super.key,
    required this.child,
    this.shrink = false,
    this.maxWidth = 560,
    this.alignment = Alignment.topCenter,
  });
  final Widget child;
  final double maxWidth;
  final Alignment alignment;

  /// Wrap the child's height (for a bottom bar); otherwise fill the parent.
  final bool shrink;
  @override
  Widget build(BuildContext context) => Align(
    alignment: alignment,
    heightFactor: shrink ? 1 : null,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// The icon's glyph: a thick arrow with round ends falling into a tray,
/// drawn in the proportions of scripts/make-icon.py. [drop] moves the arrow
/// down by that fraction of the side (for the drop animation).
class TrayGlyph extends StatelessWidget {
  const TrayGlyph({
    super.key,
    required this.size,
    required this.color,
    this.stroke = 0.088,
    this.drop = 0,
    this.shadow = false,
  });
  final double size;
  final Color color;
  final double stroke;
  final double drop;
  final bool shadow;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _TrayPainter(color, stroke, drop, shadow),
  );
}

class _TrayPainter extends CustomPainter {
  _TrayPainter(this.color, this.stroke, this.drop, this.shadow);
  final Color color;
  final double stroke;
  final double drop;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    Offset p(double x, double y) => Offset(x * s, y * s);
    final arrow = Path()
      ..moveTo(p(0.5, 0.22 + drop).dx, p(0.5, 0.22 + drop).dy)
      ..lineTo(p(0.5, 0.58 + drop).dx, p(0.5, 0.58 + drop).dy)
      ..moveTo(p(0.34, 0.43 + drop).dx, p(0.34, 0.43 + drop).dy)
      ..lineTo(p(0.5, 0.60 + drop).dx, p(0.5, 0.60 + drop).dy)
      ..lineTo(p(0.66, 0.43 + drop).dx, p(0.66, 0.43 + drop).dy);
    final tray = Path()
      ..moveTo(p(0.27, 0.64).dx, p(0.27, 0.64).dy)
      ..lineTo(p(0.27, 0.76).dx, p(0.27, 0.76).dy)
      ..lineTo(p(0.73, 0.76).dx, p(0.73, 0.76).dy)
      ..lineTo(p(0.73, 0.64).dx, p(0.73, 0.64).dy);
    Paint pen(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (shadow) {
      final sp = pen(const Color(0x59000000))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.02);
      canvas.save();
      canvas.translate(0, s * 0.02);
      canvas.drawPath(arrow, sp);
      canvas.drawPath(tray, sp);
      canvas.restore();
    }
    canvas.drawPath(arrow, pen(color));
    canvas.drawPath(tray, pen(color));
  }

  @override
  bool shouldRepaint(_TrayPainter o) =>
      o.color != color ||
      o.stroke != stroke ||
      o.drop != drop ||
      o.shadow != shadow;
}

/// The logo: the icon's tile in miniature, then the name.
class AdropMark extends StatelessWidget {
  const AdropMark({super.key, this.color = Colors.white});
  final Color color;
  @override
  Widget build(BuildContext context) {
    const side = 36.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: side,
          height: side,
          decoration: BoxDecoration(
            gradient: AdropTheme.brandGradient,
            borderRadius: BorderRadius.circular(side * 0.22),
            border: Border.all(color: Colors.white24),
          ),
          child: const TrayGlyph(
            size: side,
            color: Colors.white,
            stroke: 0.1,
            shadow: true,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          'adrop',
          style: TextStyle(
            color: color,
            fontSize: 23,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}

/// The top bar: deep teal, content in the same column as the page body.
class AdropBar extends StatelessWidget implements PreferredSizeWidget {
  const AdropBar({
    super.key,
    this.title,
    this.logo = false,
    this.actions = const [],
  });
  final String? title;
  final bool logo;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    // This page's own route, as AppBar asks it: Navigator.canPop() is true
    // on Home too while another page is over it or still animating away,
    // and Home rebuilds then (events), which showed a Back arrow on it.
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: AdropTheme.tealDeep,
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 64,
            child: Column560(
              maxWidth: pageMaxWidth(context),
              alignment: Alignment.center,
              child: Row(
                children: [
                  if (canPop)
                    IconButton(
                      tooltip: context.l10n.back,
                      color: Colors.white,
                      icon: const BrandIcon(BrandKind.back),
                      style: IconButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: 16),
                  Expanded(
                    child: logo
                        // A phone's narrow bar with every action shrinks
                        // the logo rather than overflowing.
                        ? const Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: AdropMark(),
                            ),
                          )
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              title ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ),
                  ),
                  ...actions,
                  const SizedBox(width: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A page body on the shared column: one list, or two columns when wide and
/// a [side] is given. Without [side] the content keeps the left edge at the
/// logo and is at most 560 wide.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.main, this.side});
  final List<Widget> main;
  final List<Widget>? side;

  @override
  Widget build(BuildContext context) {
    final max = pageMaxWidth(context);
    final two = side != null && max >= 1000;
    return Column560(
      maxWidth: max,
      child: two
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: main,
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: side!,
                  ),
                ),
              ],
            )
          : Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [...main, ...?side],
                ),
              ),
            ),
    );
  }
}

/// A rounded card. The role tells the kinds apart: selected (teal ring and
/// tint), self (this PC: no frame fill, dashed-quiet line), nearby and plain.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.selected = false,
    this.role = PanelRole.plain,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });

  final Widget child;
  final bool selected;
  final PanelRole role;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final dark = s.brightness == Brightness.dark;
    final sel = selected || role == PanelRole.selected;
    // Cards are told apart by fill, not by frames; only the chosen one
    // gets the teal ring.
    Color fill = color ?? s.surfaceContainerHighest;
    var border = Colors.transparent;
    var width = 0.0;
    var radius = AdropTheme.rCard;
    if (sel) {
      border = AdropTheme.tealBrand;
      width = 2.5;
      radius = 20;
      fill =
          color ?? (dark ? const Color(0xFF0F4C57) : const Color(0xFFD3EBEE));
    } else if (role == PanelRole.self) {
      fill = color ?? s.outline.withValues(alpha: dark ? 0.2 : 0.12);
      radius = 12;
    } else if (role == PanelRole.nearby) {
      fill = color ?? s.surfaceContainerHighest;
    }
    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: border, width: width),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A rounded square holding an icon: the small tile motif.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.filled = false,
    this.size = 40,
    this.color,
  });
  final BrandKind icon;
  final bool filled;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: filled ? AdropTheme.brandGradient : null,
        color: filled ? null : s.outline.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: BrandIcon(
        icon,
        size: size * 0.58,
        color: filled ? Colors.white : (color ?? s.tertiary),
      ),
    );
  }
}

/// A short status line: a dot and text, no frame. Not a button.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, this.icon, this.active = true});

  final String text;
  final IconData? icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final fg = active ? s.tertiary : s.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: fg,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// A literal command or URI fragment: the one place a mono face is used.
/// One line, ellipsised; [trailing] is the copy button inside the block.
class CodeSnippet extends StatelessWidget {
  const CodeSnippet(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final dark = s.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF031A1F) : const Color(0xFFD6E8EB),
        borderRadius: BorderRadius.circular(AdropTheme.rButton),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: s.onSurface,
              ),
            ),
          ),
          if (trailing != null) trailing! else const SizedBox(width: 14),
        ],
      ),
    );
  }
}

/// The section heading: plain bold text. Only the one that names the target
/// ([tray]) carries the icon's tray-and-arrow motif.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.tray = false, this.trailing});
  final String text;
  final bool tray;

  /// An action at the right end of the title row.
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Row(
        children: [
          if (tray) ...[
            TrayGlyph(size: 26, color: AdropTheme.tealBrand, stroke: 0.1),
            const SizedBox(width: 8),
          ],
          Text(
            text,
            style: TextStyle(
              color: s.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (trailing != null) ...[const Spacer(), trailing!],
        ],
      ),
    );
  }
}

enum BrandKind {
  back,
  check,
  files,
  folder,
  gallery,
  camera,
  qr,
  scan,
  devices,
  monitor,
  phone,
  settings,
  pair,
  revoke,
  nearby,
  queue,
  copy,
  close,
  edit,
  alert,
  powerOff,
  doc,
  clipboard,
  refresh,
  share,
}

/// Functional icons in the stroke of the app icon: 8.8% of the size, round
/// caps and joins. Colour and size come from the surrounding [IconTheme]
/// unless given.
class BrandIcon extends StatelessWidget {
  const BrandIcon(this.kind, {super.key, this.size, this.color});
  final BrandKind kind;
  final double? size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = IconTheme.of(context);
    final sz = size ?? t.size ?? 24;
    final c = color ?? t.color ?? Theme.of(context).colorScheme.onSurface;
    return CustomPaint(size: Size.square(sz), painter: _BrandPainter(kind, c));
  }
}

class _BrandPainter extends CustomPainter {
  _BrandPainter(this.kind, this.color);
  final BrandKind kind;
  final Color color;

  static Path _p(List<List<double>> pts, {bool close = false}) {
    final p = Path()..moveTo(pts[0][0], pts[0][1]);
    for (var i = 1; i < pts.length; i++) {
      p.lineTo(pts[i][0], pts[i][1]);
    }
    if (close) p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.088
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void d(Path p) => canvas.drawPath(p, pen);
    void ln(double a, double b, double c, double e) =>
        canvas.drawLine(Offset(a, b), Offset(c, e), pen);
    void rr(double x, double y, double w, double h, double r) =>
        canvas.drawRRect(
          RRect.fromLTRBR(x, y, x + w, y + h, Radius.circular(r)),
          pen,
        );
    void ci(double x, double y, double r) =>
        canvas.drawCircle(Offset(x, y), r, pen);
    void dot(double x, double y) => ln(x, y, x + 0.001, y);
    switch (kind) {
      case BrandKind.back:
        ln(0.8, 0.5, 0.22, 0.5);
        d(
          _p([
            [0.48, 0.24],
            [0.22, 0.5],
            [0.48, 0.76],
          ]),
        );
      case BrandKind.check:
        d(
          _p([
            [0.2, 0.53],
            [0.42, 0.75],
            [0.8, 0.27],
          ]),
        );
      case BrandKind.files:
        d(
          Path()
            ..moveTo(0.70, 0.30)
            ..lineTo(0.70, 0.66)
            ..arcToPoint(
              const Offset(0.30, 0.66),
              radius: const Radius.circular(0.2),
            )
            ..lineTo(0.30, 0.28)
            ..arcToPoint(
              const Offset(0.54, 0.28),
              radius: const Radius.circular(0.12),
            )
            ..lineTo(0.54, 0.64)
            ..arcToPoint(
              const Offset(0.46, 0.64),
              radius: const Radius.circular(0.04),
            )
            ..lineTo(0.46, 0.36),
        );
      case BrandKind.folder:
        d(
          _p([
            [0.14, 0.26],
            [0.38, 0.26],
            [0.48, 0.38],
            [0.86, 0.38],
            [0.86, 0.76],
            [0.14, 0.76],
          ], close: true),
        );
      case BrandKind.gallery:
        rr(0.14, 0.2, 0.72, 0.6, 0.1);
        d(
          _p([
            [0.16, 0.7],
            [0.36, 0.48],
            [0.54, 0.66],
            [0.64, 0.56],
            [0.84, 0.74],
          ]),
        );
        dot(0.68, 0.38);
      case BrandKind.camera:
        rr(0.12, 0.3, 0.76, 0.52, 0.1);
        d(
          _p([
            [0.34, 0.3],
            [0.4, 0.2],
            [0.6, 0.2],
            [0.66, 0.3],
          ]),
        );
        ci(0.5, 0.56, 0.13);
      case BrandKind.qr:
        rr(0.14, 0.14, 0.26, 0.26, 0.06);
        rr(0.6, 0.14, 0.26, 0.26, 0.06);
        rr(0.14, 0.6, 0.26, 0.26, 0.06);
        dot(0.64, 0.64);
        dot(0.84, 0.64);
        dot(0.74, 0.74);
        dot(0.64, 0.84);
        dot(0.84, 0.84);
      case BrandKind.scan:
        d(
          _p([
            [0.14, 0.34],
            [0.14, 0.14],
            [0.34, 0.14],
          ]),
        );
        d(
          _p([
            [0.66, 0.14],
            [0.86, 0.14],
            [0.86, 0.34],
          ]),
        );
        d(
          _p([
            [0.86, 0.66],
            [0.86, 0.86],
            [0.66, 0.86],
          ]),
        );
        d(
          _p([
            [0.34, 0.86],
            [0.14, 0.86],
            [0.14, 0.66],
          ]),
        );
        ln(0.24, 0.5, 0.76, 0.5);
      case BrandKind.devices:
        rr(0.1, 0.22, 0.58, 0.4, 0.08);
        ln(0.39, 0.62, 0.39, 0.76);
        ln(0.26, 0.76, 0.52, 0.76);
        rr(0.74, 0.42, 0.16, 0.38, 0.06);
      case BrandKind.monitor:
        rr(0.12, 0.2, 0.76, 0.5, 0.1);
        ln(0.5, 0.7, 0.5, 0.8);
        ln(0.32, 0.82, 0.68, 0.82);
      case BrandKind.phone:
        rr(0.28, 0.12, 0.44, 0.76, 0.1);
        dot(0.5, 0.74);
      case BrandKind.settings:
        ln(0.14, 0.28, 0.28, 0.28);
        ln(0.5, 0.28, 0.86, 0.28);
        ci(0.39, 0.28, 0.07);
        ln(0.14, 0.5, 0.52, 0.5);
        ln(0.74, 0.5, 0.86, 0.5);
        ci(0.63, 0.5, 0.07);
        ln(0.14, 0.72, 0.18, 0.72);
        ln(0.4, 0.72, 0.86, 0.72);
        ci(0.29, 0.72, 0.07);
      case BrandKind.pair:
        canvas.save();
        canvas.translate(0.5, 0.5);
        canvas.rotate(-math.pi / 4);
        rr(-0.4, -0.12, 0.34, 0.24, 0.12);
        rr(0.06, -0.12, 0.34, 0.24, 0.12);
        ln(-0.1, 0, 0.1, 0);
        canvas.restore();
      case BrandKind.revoke:
        ci(0.5, 0.5, 0.34);
        ln(0.26, 0.74, 0.74, 0.26);
      case BrandKind.nearby:
        dot(0.5, 0.7);
        for (final r in [0.17, 0.33]) {
          d(
            Path()..addArc(
              Rect.fromCircle(center: const Offset(0.5, 0.7), radius: r),
              -math.pi * 0.75,
              math.pi / 2,
            ),
          );
        }
      case BrandKind.queue:
        ci(0.5, 0.5, 0.34);
        d(
          _p([
            [0.5, 0.3],
            [0.5, 0.5],
            [0.64, 0.58],
          ]),
        );
      case BrandKind.copy:
        rr(0.36, 0.36, 0.5, 0.5, 0.1);
        d(
          _p([
            [0.24, 0.62],
            [0.24, 0.22],
            [0.62, 0.22],
          ]),
        );
      case BrandKind.close:
        ln(0.24, 0.24, 0.76, 0.76);
        ln(0.76, 0.24, 0.24, 0.76);
      case BrandKind.edit:
        d(
          _p([
            [0.22, 0.78],
            [0.26, 0.58],
            [0.62, 0.22],
            [0.78, 0.38],
            [0.42, 0.74],
          ], close: true),
        );
      case BrandKind.alert:
        ci(0.5, 0.5, 0.36);
        ln(0.5, 0.3, 0.5, 0.54);
        dot(0.5, 0.69);
      case BrandKind.powerOff:
        d(
          Path()..addArc(
            Rect.fromCircle(center: const Offset(0.5, 0.54), radius: 0.3),
            -math.pi / 2 + 0.7,
            2 * math.pi - 1.4,
          ),
        );
        ln(0.5, 0.14, 0.5, 0.46);
      case BrandKind.doc:
        d(
          _p([
            [0.26, 0.12],
            [0.56, 0.12],
            [0.76, 0.32],
            [0.76, 0.88],
            [0.26, 0.88],
          ], close: true),
        );
        d(
          _p([
            [0.56, 0.12],
            [0.56, 0.32],
            [0.76, 0.32],
          ]),
        );
      case BrandKind.clipboard:
        rr(0.24, 0.2, 0.52, 0.68, 0.1);
        rr(0.38, 0.1, 0.24, 0.16, 0.06);
      case BrandKind.refresh:
        const a0 = -math.pi / 2 + 0.5;
        const sweep = math.pi * 1.55;
        d(
          Path()..addArc(
            Rect.fromCircle(center: const Offset(0.5, 0.5), radius: 0.3),
            a0,
            sweep,
          ),
        );
        final e = a0 + sweep;
        final ex = 0.5 + 0.3 * math.cos(e);
        final ey = 0.5 + 0.3 * math.sin(e);
        final tx = -math.sin(e);
        final ty = math.cos(e);
        final nx = math.cos(e);
        final ny = math.sin(e);
        d(
          _p([
            [ex - tx * 0.13 + nx * 0.11, ey - ty * 0.13 + ny * 0.11],
            [ex + tx * 0.02, ey + ty * 0.02],
            [ex - tx * 0.13 - nx * 0.11, ey - ty * 0.13 - ny * 0.11],
          ]),
        );
      case BrandKind.share:
        ci(0.7, 0.24, 0.11);
        ci(0.28, 0.5, 0.11);
        ci(0.7, 0.76, 0.11);
        ln(0.37, 0.44, 0.61, 0.3);
        ln(0.37, 0.56, 0.61, 0.7);
    }
  }

  @override
  bool shouldRepaint(_BrandPainter o) => o.kind != kind || o.color != color;
}
