import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A pressable surface with hover, focus and press feedback.
class Tappable extends StatefulWidget {
  const Tappable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = EdgeInsets.zero,
    this.radius = 8,
    this.color,
    this.hoverColor,
    this.border,
    this.semanticLabel,
    this.selected = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? hoverColor;
  final BoxBorder? border;
  final String? semanticLabel;
  final bool selected;

  @override
  State<Tappable> createState() => _TappableState();
}

class _TappableState extends State<Tappable> {
  bool _hover = false;
  bool _down = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onTap != null;
    final active = enabled && (_hover || _focus || _down);
    final base =
        widget.color ?? (widget.selected ? p.hover : Colors.transparent);
    return Semantics(
      button: enabled,
      label: widget.semanticLabel,
      selected: widget.selected ? true : null,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onTapDown: enabled ? (_) => setState(() => _down = true) : null,
          onTapUp: enabled ? (_) => setState(() => _down = false) : null,
          onTapCancel: enabled ? () => setState(() => _down = false) : null,
          child: AnimatedScale(
            scale: _down ? 0.985 : 1,
            duration: Motion.fast,
            curve: Motion.ease,
            child: AnimatedContainer(
              duration: Motion.fast,
              padding: widget.padding,
              decoration: BoxDecoration(
                color: active ? (widget.hoverColor ?? p.hover) : base,
                borderRadius: BorderRadius.circular(widget.radius),
                border: _focus
                    ? Border.all(color: p.accent, width: 1.5)
                    : widget.border,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small rounded label, optionally with an icon.
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.icon,
    this.fg,
    this.bg,
    this.strike = false,
  });

  final String label;
  final IconData? icon;
  final Color? fg;
  final Color? bg;
  final bool strike;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = fg ?? p.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg ?? p.hover,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, size: 12.5, color: color),
          if (icon != null && label.isNotEmpty) const SizedBox(width: 4),
          if (label.isNotEmpty)
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall!.copyWith(
                  color: color,
                  decoration: strike ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.title, {
    super.key,
    this.count,
    this.trailing,
    this.color,
  });

  final String title;
  final int? count;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 22, 8, 6),
      child: Row(
        children: [
          Text(
            title,
            style: context.text.labelMedium!.copyWith(
              color: color ?? p.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text(
              '$count',
              style: context.text.labelMedium!.copyWith(color: p.faint),
            ),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.palette.hover,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: context.palette.muted),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: context.text.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium!.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Circular progress that animates between values.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    required this.size,
    this.stroke = 6,
    this.color,
    this.track,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Color? track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => CustomPaint(
        painter: _RingPainter(v, color ?? p.accent, track ?? p.hover, stroke),
        child: SizedBox.square(
          dimension: size,
          child: Center(child: child),
        ),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (value > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Thin animated progress bar.
class ProgressBar extends StatelessWidget {
  const ProgressBar({
    super.key,
    required this.value,
    this.color,
    this.height = 6,
  });

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: p.hover),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color ?? p.accent,
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bordered card.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: p.raised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: child,
    );
  }
}

/// Page frame: a large title block over centred, width-limited content.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.slivers,
    this.maxWidth = Breakpoints.contentMax,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> slivers;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    final width = MediaQuery.sizeOf(context).width;
    final available = wide ? width - 248 : width;
    final side = math.max(wide ? 40.0 : 16.0, (available - maxWidth) / 2);
    final top = MediaQuery.paddingOf(context).top;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            side + 8,
            top + (wide ? 56 : 24),
            side + 8,
            4,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      subtitle!,
                      style: context.text.bodyMedium!.copyWith(
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: wide
                            ? context.text.displaySmall
                            : context.text.headlineMedium,
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ],
            ),
          ),
        ),
        for (final sliver in slivers)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: side),
            sliver: sliver,
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 120)),
      ],
    );
  }
}

/// Shows [builder] as a dialog on wide screens and a bottom sheet on phones.
Future<T?> showAdaptiveSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 520,
}) {
  if (context.isWide) {
    return showDialog<T>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: 720),
          child: builder(context),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: builder(context),
      ),
    ),
  );
}

/// One labelled row in an editor: icon and name on the left, control on the right.
class PropertyRow extends StatelessWidget {
  const PropertyRow({
    super.key,
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            height: 36,
            child: Row(
              children: [
                Icon(icon, size: 16, color: p.muted),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium!.copyWith(color: p.muted),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Align(alignment: Alignment.centerLeft, child: child),
            ),
          ),
        ],
      ),
    );
  }
}

/// A value that opens a menu of choices when pressed.
class ChoiceButton<T> extends StatelessWidget {
  const ChoiceButton({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Empty',
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final label = options[value];
    return PopupMenuButton<_Box<T>>(
      tooltip: '',
      position: PopupMenuPosition.under,
      onSelected: (v) => onChanged(v.value),
      itemBuilder: (context) => [
        for (final e in options.entries)
          PopupMenuItem(
            value: _Box(e.key),
            height: 38,
            child: Row(
              children: [
                Expanded(child: Text(e.value)),
                if (e.key == value)
                  Icon(Icons.check, size: 16, color: p.accent),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label ?? placeholder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium!.copyWith(
                  color: label == null ? p.faint : p.text,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.unfold_more, size: 14, color: p.faint),
          ],
        ),
      ),
    );
  }
}

/// Wrapper so null can be a selectable menu value.
class _Box<T> {
  const _Box(this.value);
  final T value;
}

/// Row of colour swatches.
class ColorDots extends StatelessWidget {
  const ColorDots({super.key, required this.selected, required this.onChanged});

  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 2,
      children: [
        for (var i = 0; i < p.tags.length; i++)
          Tappable(
            radius: 20,
            padding: const EdgeInsets.all(6),
            semanticLabel: p.tags[i].name,
            selected: i == selected,
            onTap: () => onChanged(i),
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: p.tags[i].fg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: i == selected ? p.text : Colors.transparent,
                  width: 2,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Header strip shared by the editors.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 10, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: context.text.labelMedium!.copyWith(
                color: context.palette.muted,
              ),
            ),
          ),
          ...actions,
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }
}
