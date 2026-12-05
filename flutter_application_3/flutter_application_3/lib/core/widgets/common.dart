import '../i18n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show Bidi;

import '../network/api_exception.dart';
import '../theme/app_colors.dart';
import '../utils/format.dart';

/// Breakpoints used across the app.
class Breakpoints {
  static const compact = 600.0;
  static const medium = 900.0;
  static const expanded = 1200.0;
  static bool isCompact(BuildContext c) => MediaQuery.sizeOf(c).width < compact;
  static bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= medium;
}

/// Standard scrollable page body with a max readable width.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.maxWidth = 1200, this.onRefresh});
  final List<Widget> children;
  final double maxWidth;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final pad = Breakpoints.isCompact(context) ? 16.0 : 28.0;
    final list = ListView(
      padding: EdgeInsets.fromLTRB(pad, pad * 0.75, pad, pad * 2),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Page title row with optional supporting text and actions.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr(title), style: t.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Breakpoints.isCompact(context) || actions.isEmpty
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              heading,
              if (actions.isNotEmpty) ...[const SizedBox(height: 14), Wrap(spacing: 10, runSpacing: 10, children: actions)],
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: heading),
              const SizedBox(width: 16),
              Wrap(spacing: 10, runSpacing: 10, children: actions),
            ]),
    );
  }
}

/// A bordered surface with an optional title row.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(20)});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Row(children: [
                Expanded(child: Text(tr(title!), style: Theme.of(context).textTheme.titleMedium)),
                ?trailing,
              ]),
              const SizedBox(height: 16),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// A headline number. Used in dashboards; colour is reserved for meaning, not decoration.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.icon, this.hint, this.onTap, this.emphasis = false});
  final String label;
  final String value;
  final IconData? icon;
  final String? hint;
  final VoidCallback? onTap;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final fg = emphasis ? Colors.white : scheme.onSurface;
    return Material(
      color: emphasis ? AppColors.navy : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: emphasis ? BorderSide.none : BorderSide(color: scheme.outline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: emphasis ? AppColors.tealOnDark : AppColors.slate),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(tr(label),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelMedium?.copyWith(color: emphasis ? Colors.white70 : null)),
                ),
              ]),
              const SizedBox(height: 10),
              Text(value, style: t.headlineMedium?.copyWith(color: fg, fontSize: 30)),
              if (hint != null) ...[
                const SizedBox(height: 2),
                Text(hint!, style: t.bodySmall?.copyWith(color: emphasis ? Colors.white60 : null)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lays children out in a responsive grid of equal-width cells.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minItemWidth = 220, this.spacing = 14});
  final List<Widget> children;
  final double minItemWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final columns = (c.maxWidth / minItemWidth).floor().clamp(1, children.isEmpty ? 1 : children.length);
      final width = (c.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final child in children) SizedBox(width: width, child: child)],
      );
    });
  }
}

/// Coloured pill for status / stage values.
class StatusChip extends StatelessWidget {
  const StatusChip(this.value, {super.key, this.label});
  final String value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(value);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label != null ? tr(label!) : Fmt.enumLabel(value),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.highlighted = false, this.muted = false});
  final String label;
  final bool highlighted;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = highlighted ? AppColors.teal : (muted ? AppColors.slate : scheme.onSurface);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.teal.withValues(alpha: 0.12) : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: highlighted ? AppColors.teal.withValues(alpha: 0.4) : scheme.outline),
      ),
      child: Text(tr(label),
          // Skills like "C#" are Latin text: lay them out left-to-right even in the Arabic UI.
          textDirection: Bidi.detectRtlDirectionality(tr(label)) ? TextDirection.rtl : TextDirection.ltr,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              decoration: muted ? TextDecoration.lineThrough : null,
              fontWeight: FontWeight.w600)),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 36});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    final palette = [AppColors.blue, AppColors.navyLight, AppColors.teal, AppColors.info];
    final color = palette[name.hashCode.abs() % palette.length];
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: color.withValues(alpha: 0.14),
      child: Text(initials,
          style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size * 0.36, letterSpacing: 0.2)),
    );
  }
}

/// Explains why a list is empty and what to do next.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(color: AppColors.blue.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
          child: Icon(icon, color: AppColors.blue),
        ),
        const SizedBox(height: 14),
        Text(tr(title), style: t.titleMedium, textAlign: TextAlign.center),
        if (message != null) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(tr(message!), style: t.bodyMedium?.copyWith(color: t.bodySmall?.color), textAlign: TextAlign.center),
          ),
        ],
        if (action != null) ...[const SizedBox(height: 16), action!],
      ]),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final denied = e is ApiException && (e.isForbidden || e.isNotFound);
    return EmptyState(
      icon: denied ? Icons.lock_outline : Icons.cloud_off_outlined,
      title: denied ? (e.isNotFound ? tr('Not found') : tr('Access denied')) : tr('Could not load this page'),
      message: errorMessage(error),
      action: onRetry == null || denied ? null : OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(tr('Try again'))),
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key});
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()));
}

/// Renders an [AsyncValue] with consistent loading / error states.
class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({super.key, required this.value, required this.builder, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        data: builder,
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e, onRetry: onRetry),
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
      );
}

/// Label/value pair used in detail views.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 150, child: Text(tr(label), style: t.bodySmall)),
        Expanded(child: Text(value.isEmpty ? '—' : value, style: t.bodyMedium)),
      ]),
    );
  }
}

/// Score from 0–100 shown as a ring with the number inside.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 64});
  final double score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = score >= 75 ? AppColors.teal : (score >= 50 ? AppColors.blue : AppColors.warning);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: (score / 100).clamp(0, 1),
            strokeWidth: size / 9,
            backgroundColor: Theme.of(context).colorScheme.outline,
            color: color,
            strokeCap: StrokeCap.round,
          ),
        ),
        Text(score.toStringAsFixed(0),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: size * 0.28, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

// ---------------------------------------------------------------- feedback helpers

void showToast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(tr(message)),
      backgroundColor: error ? AppColors.danger : AppColors.navy,
    ));
}

Future<bool> confirmAction(BuildContext context,
    {required String title, required String message, required String confirmLabel, bool destructive = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr(title)),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(tr(message))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Runs an API action with a toast for success/failure. Returns the result or null on failure.
Future<T?> runAction<T>(BuildContext context, Future<T> Function() action, {String? success}) async {
  try {
    final r = await action();
    if (success != null && context.mounted) showToast(context, success);
    return r;
  } catch (e) {
    if (context.mounted) showToast(context, errorMessage(e), error: true);
    return null;
  }
}

/// A button that shows a spinner while its async action runs.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.outlined = false, this.destructive = false});
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;
  final bool destructive;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    final child = _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(widget.label);
    final icon = widget.icon == null || _busy ? null : Icon(widget.icon, size: 18);
    if (widget.outlined) {
      return icon == null
          ? OutlinedButton(onPressed: onPressed, child: child)
          : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: child);
    }
    final style = widget.destructive ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null;
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: child)
        : FilledButton.icon(style: style, onPressed: onPressed, icon: icon, label: child);
  }
}

/// Simple pager for server-paged lists.
class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.totalPages, required this.total, required this.onPage});
  final int page;
  final int totalPages;
  final int total;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (totalPages <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text(tr('Page {0} of {1} ({2} total)', [page, totalPages, total]), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(width: 8),
        IconButton(tooltip: tr('Previous page'), onPressed: page > 1 ? () => onPage(page - 1) : null, icon: const Icon(Icons.chevron_left)),
        IconButton(tooltip: tr('Next page'), onPressed: page < totalPages ? () => onPage(page + 1) : null, icon: const Icon(Icons.chevron_right)),
      ]),
    );
  }
}
