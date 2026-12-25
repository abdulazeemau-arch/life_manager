import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../domain/dates.dart';

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.color, this.onTap, this.margin});

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 12),
      child: Material(
        color: color ?? pal.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: pal.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

class CardHeader extends StatelessWidget {
  const CardHeader(this.title, {super.key, this.trailing, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          if (subtitle != null) Text(subtitle!, style: TextStyle(fontSize: 12, color: pal.muted)),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .5, color: Pal.of(context).text2),
        ),
      );
}

/// Segmented control with string values.
class SegmentTabs extends StatelessWidget {
  const SegmentTabs({super.key, required this.options, required this.selected, required this.onChanged});

  /// value -> label
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [for (final e in options.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {selected},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        ),
      );
}

/// Day / Month / Year switch + previous / next navigator.
class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.period, required this.onChanged});

  final Period period;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final t = today();
    return Column(
      children: [
        SegmentTabs(
          options: const {'day': 'Day', 'month': 'Month', 'year': 'Year'},
          selected: period.type.name,
          onChanged: (v) => onChanged(Period(PeriodType.values.byName(v), period.type == PeriodType.day ? period.anchor : t)),
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous ${period.noun}',
              icon: Icon(Icons.chevron_left, color: pal.accent),
              onPressed: () => onChanged(period.shift(-1)),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(Period(period.type, t)),
                child: Text(period.label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            IconButton(
              tooltip: 'Next ${period.noun}',
              icon: Icon(Icons.chevron_right, color: period.canGoNext(t) ? pal.accent : pal.grid),
              onPressed: period.canGoNext(t) ? () => onChanged(period.shift(1)) : null,
            ),
          ],
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.meta, this.onTap, this.metaWidget});

  final String label;
  final String value;
  final String? meta;
  final Widget? metaWidget;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return AppCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: pal.text2), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 2),
          if (metaWidget != null) metaWidget!,
          if (meta != null) Text(meta!, style: TextStyle(fontSize: 12, color: pal.muted), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

/// Two tiles per row.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.columns = 2});
  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 10),
                Expanded(child: i + j < children.length ? children[i + j] : const SizedBox()),
              ],
            ],
          ),
        ),
      ));
    }
    return Column(children: rows);
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.color, this.height = 8});

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value.isNaN ? 0 : value.clamp(0, 1).toDouble(),
        minHeight: height,
        backgroundColor: pal.grid,
        valueColor: AlwaysStoppedAnimation(color ?? pal.accent),
      ),
    );
  }
}

enum StatusKind { good, warning, critical }

/// Status label: icon + text, never color alone.
class StatusPill extends StatelessWidget {
  const StatusPill(this.kind, this.text, {super.key});

  final StatusKind kind;
  final String text;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final (Color bg, Color fg, String icon) = switch (kind) {
      StatusKind.good => (Pal.good.withAlpha(38), pal.up, '✓'),
      StatusKind.warning => (Pal.warning.withAlpha(56), pal.text, '⚠️'),
      StatusKind.critical => (Pal.critical.withAlpha(38), Pal.critical, '⛔'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text('$icon $text', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
    );
  }
}

/// Label + value row with a horizontal progress bar.
class HBarRow extends StatelessWidget {
  const HBarRow({super.key, required this.label, required this.valueText, required this.fraction, this.color, this.trailing, this.onTap});

  final String label, valueText;
  final double fraction;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
              Text(valueText, style: TextStyle(fontSize: 13, color: pal.text2, fontFeatures: const [FontFeature.tabularFigures()])),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ]),
            const SizedBox(height: 4),
            ProgressBar(fraction, color: color),
          ],
        ),
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: TextStyle(fontSize: 13, color: Pal.of(context).muted)),
            if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      );
}

class EmojiAvatar extends StatelessWidget {
  const EmojiAvatar(this.emoji, {super.key, this.size = 36});
  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Pal.of(context).accentSoft, shape: BoxShape.circle),
        child: Text(emoji, style: TextStyle(fontSize: size * 0.47)),
      );
}

/// Delta text like "▲ 4" with color + arrow (never color alone).
class DeltaText extends StatelessWidget {
  const DeltaText(this.delta, {super.key, this.suffix = '', this.higherIsBetter = true, this.format});

  final num delta;
  final String suffix;
  final bool higherIsBetter;
  final String Function(num)? format;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    if (delta == 0) return Text('– no change$suffix', style: TextStyle(fontSize: 12, color: pal.muted));
    final good = (delta > 0) == higherIsBetter;
    final txt = format == null ? '${delta.abs()}' : format!(delta.abs());
    return Text('${delta > 0 ? '▲' : '▼'} $txt$suffix',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: good ? pal.up : pal.down));
  }
}

/// Renders an AsyncValue without flashing a spinner on reloads.
Widget asyncView<T>(AsyncValue<T> value, Widget Function(T data) builder) => value.when(
      skipLoadingOnReload: true,
      data: builder,
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator())),
      error: (e, st) => Center(
        child: Padding(padding: const EdgeInsets.all(24), child: Text('Something went wrong.\n$e', textAlign: TextAlign.center)),
      ),
    );

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String confirm = 'Delete'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: Text(confirm)),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(
  BuildContext context,
  String title, {
  String? initial,
  String? hint,
  TextInputType? keyboardType,
  bool obscure = false,
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        obscureText: obscure,
        keyboardType: keyboardType,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('OK')),
      ],
    ),
  );
}

/// A labeled dropdown built on DropdownButton (stable API).
class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({super.key, required this.label, required this.value, required this.items, required this.onChanged});

  final String label;
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4)),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isExpanded: true,
              value: value,
              items: [for (final e in items.entries) DropdownMenuItem<T>(value: e.key, child: Text(e.value))],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      );
}

/// Padding for scrollable tab pages.
const pagePadding = EdgeInsets.fromLTRB(16, 8, 16, 24);
