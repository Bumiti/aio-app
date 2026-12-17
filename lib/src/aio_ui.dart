import 'package:material_ui/material_ui.dart';

import 'tily_theme.dart';

/// One readable column on phones, tablets and web.
class AioColumn extends StatelessWidget {
  const AioColumn({
    super.key,
    required this.child,
    this.width = AioStyle.maxWidth,
  });
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    ),
  );
}

class AioIcon extends StatelessWidget {
  const AioIcon(this.icon, {super.key, this.color, this.size = 44});
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.primary;
    final dark = scheme.brightness == Brightness.dark;
    final background = Color.alphaBlend(
      tint.withValues(alpha: dark ? .21 : .10),
      scheme.surfaceContainerLowest,
    );
    var ink = tint;
    for (var i = 0; i < 6; i++) {
      final ratio =
          (ink.computeLuminance() + .05) /
          (background.computeLuminance() + .05);
      if (ratio >= 4 || ratio <= 1 / 4) break;
      ink = Color.lerp(ink, scheme.onSurface, .24)!;
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: size >= 48 ? AioStyle.card : AioStyle.field,
      ),
      child: Icon(icon, size: size >= 48 ? 26 : 22, color: ink),
    );
  }
}

class AioSection extends StatelessWidget {
  const AioSection(this.title, {super.key, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (action != null)
          Flexible(
            fit: FlexFit.loose,
            child: Align(alignment: Alignment.centerRight, child: action),
          ),
      ],
    ),
  );
}

class AioStateView extends StatelessWidget {
  const AioStateView(
    this.title, {
    super.key,
    this.icon = Icons.inbox_outlined,
    this.detail,
    this.onRetry,
  });
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AioIcon(onRetry == null ? icon : Icons.cloud_off_outlined, size: 52),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(
              detail!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
        ],
      ),
    );
  }
}

class AioLoading extends StatelessWidget {
  const AioLoading({super.key, this.label = 'Đang tải…'});
  final String label;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 12),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    ),
  );
}

class AioSummary extends StatelessWidget {
  const AioSummary({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final primary = scheme.brightness == Brightness.dark
        ? scheme.primaryContainer
        : scheme.primary;
    return ClipRRect(
      borderRadius: AioStyle.hero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(const Color(0xff081916), primary, .26)!,
              Color.lerp(const Color(0xff06231e), primary, .58)!,
            ],
          ),
        ),
        child: CustomPaint(
          painter: MediaQuery.textScalerOf(context).scale(14) > 17
              ? null
              : const _Rings(),
          child: Material(
            type: MaterialType.transparency,
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyMedium!
                  .copyWith(color: Colors.white),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

// The open rings echo the O of the app mark.
class _Rings extends CustomPainter {
  const _Rings();
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width - 4, size.height * .22);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var n = 0; n < 5; n++) {
      pen.color = Colors.white.withValues(alpha: .16 - .024 * n);
      canvas.drawCircle(c, 50 + n * 23, pen);
    }
    canvas.drawCircle(
      c + const Offset(-58, 44),
      4,
      Paint()..color = const Color(0xffffc363),
    );
    canvas.drawCircle(
      c + const Offset(-33, 91),
      2.5,
      Paint()..color = const Color(0xffa1e7c7),
    );
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => false;
}

class AioTotal extends StatelessWidget {
  const AioTotal(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      style: Theme.of(context).textTheme.headlineLarge!.copyWith(
        color: Colors.white,
        letterSpacing: -.6,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );
}
