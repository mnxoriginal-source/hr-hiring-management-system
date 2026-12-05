import '../i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_colors.dart';

/// The approved "Connection H" mark, rendered from the original SVG asset (never redrawn).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
        onDark || Theme.of(context).brightness == Brightness.dark ? 'assets/brand/logo-icon-dark.svg' : 'assets/brand/logo-icon.svg',
        width: size,
        height: size,
        semanticsLabel: tr('HR Hiring Management System'),
      );
}

/// Horizontal lockup: mark + wordmark.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.onDark = false, this.markSize = 34, this.compact = false});
  final bool onDark;
  final double markSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dark = onDark || Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.navy;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: markSize, onDark: dark),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('HR Hiring'), style: t.titleMedium?.copyWith(color: ink, fontWeight: FontWeight.w800, height: 1.05)),
            if (!compact)
              Text(tr('Management System'),
                  style: t.labelSmall?.copyWith(color: dark ? Colors.white60 : AppColors.slate, height: 1.2)),
          ],
        ),
      ],
    );
  }
}

/// The diagonal teal bar from the mark, used as the "connection" between two progress points.
/// This is the one signature element of the interface.
class ConnectorBar extends StatelessWidget {
  const ConnectorBar({super.key, required this.active, this.height = 6});
  final bool active;
  final double height;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(double.infinity, height),
        painter: _ConnectorPainter(active ? AppColors.teal : Theme.of(context).colorScheme.outline),
      );
}

class _ConnectorPainter extends CustomPainter {
  _ConnectorPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // A parallelogram rising left→right, echoing the mark's diagonal.
    final rise = size.height * 0.9;
    final p = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width, size.height - rise)
      ..lineTo(size.width, 0)
      ..lineTo(0, rise)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ConnectorPainter old) => old.color != color;
}
