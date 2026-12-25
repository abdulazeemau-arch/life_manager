import 'dart:math';

import 'package:flutter/material.dart';

import '../app/theme.dart';

TextPainter _tp(String text, TextStyle style, {TextAlign align = TextAlign.center}) =>
    TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textAlign: align)..layout();

/// Life Wheel radar. [values] are 0..10; [labels] are short (emoji).
class RadarChart extends StatelessWidget {
  const RadarChart({super.key, required this.values, required this.labels, this.size = 280, this.compact = false});

  final List<double> values;
  final List<String> labels;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _RadarPainter(values, labels, Pal.of(context), compact)),
      );
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.values, this.labels, this.pal, this.compact);

  final List<double> values;
  final List<String> labels;
  final Pal pal;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    final c = size.center(Offset.zero);
    final r = size.width / 2 - (compact ? 3 : 30);
    final grid = Paint()
      ..color = pal.grid
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    if (n < 3) {
      canvas.drawCircle(c, r, grid);
      return;
    }
    Offset pt(int i, double v) {
      final a = -pi / 2 + i * 2 * pi / n;
      return c + Offset(cos(a), sin(a)) * (r * v / 10);
    }

    Path ring(double v) {
      final p = Path();
      for (var i = 0; i < n; i++) {
        final o = pt(i, v);
        i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
      }
      return p..close();
    }

    for (final v in compact ? const [10.0] : const [2.0, 4.0, 6.0, 8.0, 10.0]) {
      canvas.drawPath(ring(v), grid);
    }
    if (!compact) {
      for (var i = 0; i < n; i++) {
        canvas.drawLine(c, pt(i, 10), grid);
        final tp = _tp(labels[i], const TextStyle(fontSize: 15));
        tp.paint(canvas, pt(i, 12.4) - Offset(tp.width / 2, tp.height / 2));
      }
    }
    final shape = Path();
    for (var i = 0; i < n; i++) {
      final o = pt(i, values[i].clamp(0, 10).toDouble());
      i == 0 ? shape.moveTo(o.dx, o.dy) : shape.lineTo(o.dx, o.dy);
    }
    shape.close();
    canvas.drawPath(shape, Paint()..color = pal.accent.withAlpha(46));
    canvas.drawPath(
      shape,
      Paint()
        ..color = pal.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = compact ? 1.5 : 2
        ..strokeJoin = StrokeJoin.round,
    );
    if (!compact) {
      for (var i = 0; i < n; i++) {
        final o = pt(i, values[i].clamp(0, 10).toDouble());
        canvas.drawCircle(o, 5, Paint()..color = pal.card);
        canvas.drawCircle(o, 3.5, Paint()..color = pal.accent);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => true;
}

class DonutSegment {
  const DonutSegment(this.label, this.value, this.color, {this.valueText});
  final String label;
  final double value;
  final Color color;
  final String? valueText;
}

/// Donut with 2px gaps between segments.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.segments, this.size = 130, this.center = '', this.sub = ''});

  final List<DonutSegment> segments;
  final double size;
  final String center, sub;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size.square(size), painter: _DonutPainter(segments, pal)),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FittedBox(child: Text(center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: 10, color: pal.muted)),
            ]),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments, this.pal);
  final List<DonutSegment> segments;
  final Pal pal;

  @override
  void paint(Canvas canvas, Size size) {
    const sw = 18.0;
    final rect = Rect.fromLTWH(sw / 2, sw / 2, size.width - sw, size.height - sw);
    final total = segments.fold<double>(0, (s, x) => s + max(0, x.value));
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;
    if (total <= 0) {
      canvas.drawArc(rect, 0, 2 * pi, false, base..color = pal.grid);
      return;
    }
    final r = rect.width / 2;
    final gap = segments.length > 1 ? 2 / r : 0.0;
    var start = -pi / 2;
    for (final s in segments) {
      if (s.value <= 0) continue;
      final sweep = s.value / total * 2 * pi;
      canvas.drawArc(rect, start + gap / 2, max(sweep - gap, 0.001), false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..color = s.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) => true;
}

/// Legend rows: swatch, label, value (+ optional share).
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.segments, this.showShare = true});
  final List<DonutSegment> segments;
  final bool showShare;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final total = segments.fold<double>(0, (s, x) => s + x.value);
    return Column(
      children: [
        for (final s in segments)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Expanded(child: Text(s.label, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
              Text(
                '${s.valueText ?? s.value.toStringAsFixed(0)}${showShare && total > 0 ? ' · ${(s.value / total * 100).round()}%' : ''}',
                style: TextStyle(fontSize: 12, color: pal.text2, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ]),
          ),
      ],
    );
  }
}

/// Donut + legend side by side.
class DonutWithLegend extends StatelessWidget {
  const DonutWithLegend({super.key, required this.segments, required this.center, this.sub = ''});
  final List<DonutSegment> segments;
  final String center, sub;

  @override
  Widget build(BuildContext context) => Row(children: [
        DonutChart(segments: segments, center: center, sub: sub),
        const SizedBox(width: 14),
        Expanded(child: ChartLegend(segments: segments)),
      ]);
}

/// Tap-to-inspect caption shared by bar and line charts.
class _InspectCaption extends StatelessWidget {
  const _InspectCaption(this.text);
  final String? text;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return SizedBox(
      height: 20,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text ?? 'Tap the chart for details',
          style: TextStyle(fontSize: 12, color: text == null ? pal.muted : pal.text, fontWeight: text == null ? FontWeight.w400 : FontWeight.w600),
        ),
      ),
    );
  }
}

/// Vertical bars with rounded tops. Tap a bar to see its value.
class BarChart extends StatefulWidget {
  const BarChart({
    super.key,
    required this.values,
    required this.labels,
    this.height = 130,
    this.maxValue,
    this.color,
    this.format,
    this.labelEvery = 1,
    this.shortLabel,
  });

  final List<double> values;
  final List<String> labels;
  final double height;
  final double? maxValue;
  final Color? color;
  final String Function(double)? format;
  final int labelEvery;
  final String Function(String)? shortLabel;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? sel;

  String _fmt(double v) => widget.format?.call(v) ?? v.toStringAsFixed(0);

  void _select(double dx, double w) {
    final n = widget.values.length;
    if (n == 0) return;
    setState(() => sel = (dx / (w / n)).floor().clamp(0, n - 1).toInt());
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final n = widget.values.length;
    final short = widget.shortLabel;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _InspectCaption(sel == null || sel! >= n ? null : '${widget.labels[sel!]}: ${_fmt(widget.values[sel!])}'),
      LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          onTapDown: (d) => _select(d.localPosition.dx, w),
          onHorizontalDragUpdate: (d) => _select(d.localPosition.dx, w),
          child: CustomPaint(
            size: Size(w, widget.height),
            painter: _BarPainter(
              values: widget.values,
              labels: short == null ? widget.labels : [for (final l in widget.labels) short(l)],
              maxValue: widget.maxValue,
              color: widget.color ?? pal.series[0],
              labelEvery: widget.labelEvery,
              selected: sel,
              pal: pal,
            ),
          ),
        );
      }),
    ]);
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.values,
    required this.labels,
    required this.maxValue,
    required this.color,
    required this.labelEvery,
    required this.selected,
    required this.pal,
  });

  final List<double> values;
  final List<String> labels;
  final double? maxValue;
  final Color color;
  final int labelEvery;
  final int? selected;
  final Pal pal;

  @override
  void paint(Canvas canvas, Size size) {
    const pb = 18.0, pt = 8.0;
    final n = values.length;
    final base = size.height - pb;
    final gridPaint = Paint()
      ..color = pal.grid
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(0, pt), Offset(size.width, pt), gridPaint);
    canvas.drawLine(Offset(0, (base + pt) / 2), Offset(size.width, (base + pt) / 2), gridPaint);
    if (n == 0) return;
    final mx = maxValue ?? max(values.reduce(max) * 1.1, 1.0);
    final step = size.width / n;
    final bw = max(2.0, min(26.0, step - max(2.0, step * 0.3)));
    final labelStyle = const TextStyle(fontSize: 10).copyWith(color: pal.muted);
    for (var i = 0; i < n; i++) {
      final v = values[i];
      final x = i * step + (step - bw) / 2;
      final h = (v / mx).clamp(0.0, 1.0).toDouble() * (base - pt);
      if (v > 0) {
        final r = Radius.circular(min(4, min(bw / 2, h)));
        final rr = RRect.fromLTRBAndCorners(x, base - h, x + bw, base, topLeft: r, topRight: r);
        final faded = selected != null && selected != i;
        canvas.drawRRect(rr, Paint()..color = faded ? color.withAlpha(110) : color);
      }
      if (i % max(1, labelEvery) == 0) {
        final tp = _tp(labels[i], labelStyle);
        tp.paint(canvas, Offset(i * step + step / 2 - tp.width / 2, size.height - tp.height));
      }
    }
    canvas.drawLine(Offset(0, base), Offset(size.width, base), Paint()
      ..color = pal.axis
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(covariant _BarPainter old) => true;
}

/// Line chart with area fill, y ticks and a tap crosshair. Null values are gaps.
class LineChart extends StatefulWidget {
  const LineChart({super.key, required this.values, required this.labels, this.height = 130, this.format, this.labelEvery = 1, this.minValue, this.maxValue});

  final List<double?> values;
  final List<String> labels;
  final double height;
  final String Function(double)? format;
  final int labelEvery;
  final double? minValue, maxValue;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> {
  int? sel;

  String _fmt(double v) => widget.format?.call(v) ?? v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final n = widget.values.length;
    const pl = 40.0, pr = 8.0;
    int idxFor(double dx, double w) {
      if (n <= 1) return 0;
      return ((dx - pl) / ((w - pl - pr) / (n - 1))).round().clamp(0, n - 1).toInt();
    }

    final selVal = sel == null || sel! >= n ? null : widget.values[sel!];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _InspectCaption(sel == null || sel! >= n ? null : '${widget.labels[sel!]}: ${selVal == null ? 'no data' : _fmt(selVal)}'),
      LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          onTapDown: (d) => setState(() => sel = idxFor(d.localPosition.dx, w)),
          onHorizontalDragUpdate: (d) => setState(() => sel = idxFor(d.localPosition.dx, w)),
          child: CustomPaint(
            size: Size(w, widget.height),
            painter: _LinePainter(
              values: widget.values,
              labels: widget.labels,
              fmt: _fmt,
              labelEvery: widget.labelEvery,
              selected: sel,
              pal: pal,
              pl: pl,
              pr: pr,
              minValue: widget.minValue,
              maxValue: widget.maxValue,
            ),
          ),
        );
      }),
    ]);
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.values,
    required this.labels,
    required this.fmt,
    required this.labelEvery,
    required this.selected,
    required this.pal,
    required this.pl,
    required this.pr,
    this.minValue,
    this.maxValue,
  });

  final List<double?> values;
  final List<String> labels;
  final String Function(double) fmt;
  final int labelEvery;
  final int? selected;
  final Pal pal;
  final double pl, pr;
  final double? minValue, maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    const pb = 18.0, pt = 10.0;
    final n = values.length;
    final present = values.whereType<double>().toList();
    final tickStyle = TextStyle(fontSize: 10, color: pal.muted);
    final gridPaint = Paint()
      ..color = pal.grid
      ..strokeWidth = 1;
    if (n == 0 || present.isEmpty) {
      canvas.drawLine(Offset(pl, size.height - pb), Offset(size.width - pr, size.height - pb), gridPaint);
      final tp = _tp('No data yet', tickStyle);
      tp.paint(canvas, Offset(size.width / 2 - tp.width / 2, size.height / 2 - tp.height / 2));
      return;
    }
    var mn = minValue ?? present.reduce(min);
    var mx = maxValue ?? present.reduce(max);
    if (minValue == null || maxValue == null) {
      final pad = (mx - mn) * 0.15;
      final p = pad == 0 ? max(1.0, mx.abs() * 0.1) : pad;
      if (minValue == null) mn -= p;
      if (maxValue == null) mx += p;
    }
    if (mx == mn) mx = mn + 1;
    double x(int i) => n == 1 ? (pl + size.width - pr) / 2 : pl + i * (size.width - pl - pr) / (n - 1);
    double y(double v) => pt + (1 - (v - mn) / (mx - mn)) * (size.height - pb - pt);

    for (var k = 0; k <= 2; k++) {
      final v = mn + (mx - mn) * k / 2;
      final yy = y(v);
      canvas.drawLine(Offset(pl, yy), Offset(size.width - pr, yy), gridPaint);
      final tp = _tp(fmt(v), tickStyle, align: TextAlign.right);
      tp.paint(canvas, Offset(pl - 6 - tp.width, yy - tp.height / 2));
    }

    final line = Path();
    final area = Path();
    var started = false;
    int? lastIdx;
    double? firstX;
    for (var i = 0; i < n; i++) {
      final v = values[i];
      if (v == null) continue;
      final o = Offset(x(i), y(v));
      if (!started) {
        line.moveTo(o.dx, o.dy);
        area.moveTo(o.dx, size.height - pb);
        area.lineTo(o.dx, o.dy);
        firstX = o.dx;
        started = true;
      } else {
        line.lineTo(o.dx, o.dy);
        area.lineTo(o.dx, o.dy);
      }
      lastIdx = i;
    }
    final color = pal.series[0];
    if (lastIdx != null && firstX != null) {
      area
        ..lineTo(x(lastIdx), size.height - pb)
        ..lineTo(firstX, size.height - pb)
        ..close();
      canvas.drawPath(area, Paint()..color = color.withAlpha(26));
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
      final last = Offset(x(lastIdx), y(values[lastIdx]!));
      canvas.drawCircle(last, 6.5, Paint()..color = pal.card);
      canvas.drawCircle(last, 4.5, Paint()..color = color);
    }
    if (selected != null && selected! < n) {
      final sx = x(selected!);
      final dash = Paint()
        ..color = pal.muted
        ..strokeWidth = 1;
      for (var yy = pt; yy < size.height - pb; yy += 6) {
        canvas.drawLine(Offset(sx, yy), Offset(sx, min(yy + 3, size.height - pb)), dash);
      }
      final v = values[selected!];
      if (v != null) {
        canvas.drawCircle(Offset(sx, y(v)), 6.5, Paint()..color = pal.card);
        canvas.drawCircle(Offset(sx, y(v)), 4.5, Paint()..color = color);
      }
    }
    for (var i = 0; i < n; i++) {
      if (i % max(1, labelEvery) == 0 || i == n - 1) {
        final tp = _tp(labels[i], tickStyle);
        final lx = (x(i) - tp.width / 2).clamp(0.0, size.width - tp.width).toDouble();
        if (i == n - 1 && i % max(1, labelEvery) != 0 && n > 1 && x(i) - x(i - 1) < tp.width) continue;
        tp.paint(canvas, Offset(lx, size.height - tp.height));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => true;
}

/// Completion ring with centered text.
class RingChart extends StatelessWidget {
  const RingChart({super.key, required this.fraction, this.size = 72, this.stroke = 8, this.center});

  final double fraction;
  final double size, stroke;
  final String? center;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: Size.square(size), painter: _RingPainter(fraction.isNaN ? 0 : fraction.clamp(0, 1).toDouble(), stroke, pal)),
        Text(center ?? '${(fraction * 100).round()}%', style: TextStyle(fontSize: size / 4.2, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f, this.stroke, this.pal);
  final double f, stroke;
  final Pal pal;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * pi, false, p..color = pal.grid);
    if (f > 0) canvas.drawArc(rect, -pi / 2, 2 * pi * f, false, p..color = pal.accent);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.f != f;
}

/// Calendar heatmap for one month (Monday first). [values] has one entry per day; null = no data / future.
class MonthHeatmap extends StatelessWidget {
  const MonthHeatmap({super.key, required this.year, required this.month, required this.values, this.todayIndex, this.tipFor});

  final int year, month;
  final List<double?> values;
  final int? todayIndex;
  final String Function(int dayIndex)? tipFor;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final offset = DateTime(year, month, 1).weekday - 1;
    final cells = <Widget>[
      for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
        Center(child: Text(d, style: TextStyle(fontSize: 10, color: pal.muted))),
      for (var i = 0; i < offset; i++) const SizedBox(),
      for (var i = 0; i < values.length; i++)
        GestureDetector(
          onTap: tipFor == null ? null : () => _tip(context, tipFor!(i)),
          child: Container(
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: pal.seqColor(values[i]),
              borderRadius: BorderRadius.circular(6),
              border: i == todayIndex ? Border.all(color: pal.text, width: 2) : null,
            ),
            child: Text(
              '${i + 1}',
              style: TextStyle(
                fontSize: 11,
                color: values[i] == null ? pal.axis : (pal.seqIsDark(values[i]) ? Colors.white : pal.text2),
              ),
            ),
          ),
        ),
    ];
    return Column(children: [
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: cells,
      ),
      HeatLegend(pal: pal),
    ]);
  }
}

void _tip(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating, duration: const Duration(milliseconds: 1500)));
}

class HeatLegend extends StatelessWidget {
  const HeatLegend({super.key, required this.pal, this.low = 'Less', this.high = 'More'});
  final Pal pal;
  final String low, high;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          Text(low, style: TextStyle(fontSize: 10, color: pal.muted)),
          const SizedBox(width: 4),
          for (final c in [pal.grid, ...pal.seq])
            Container(width: 10, height: 10, margin: const EdgeInsets.only(right: 2), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 2),
          Text(high, style: TextStyle(fontSize: 10, color: pal.muted)),
        ]),
      );
}

/// 53 x 7 heatmap for a year. [values] has one entry per day of the year; null = future / no data.
class YearHeatmap extends StatelessWidget {
  const YearHeatmap({super.key, required this.year, required this.values, this.tipFor});

  final int year;
  final List<double?> values;
  final String Function(int dayIndex)? tipFor;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final offset = DateTime(year, 1, 1).weekday - 1;
    return Column(children: [
      LayoutBuilder(builder: (context, c) {
        final cell = c.maxWidth / 53;
        final h = cell * 7;
        return GestureDetector(
          onTapDown: tipFor == null
              ? null
              : (d) {
                  final col = (d.localPosition.dx / cell).floor();
                  final row = (d.localPosition.dy / cell).floor();
                  final idx = col * 7 + row - offset;
                  if (idx >= 0 && idx < values.length && values[idx] != null) _tip(context, tipFor!(idx));
                },
          child: CustomPaint(size: Size(c.maxWidth, h), painter: _YearPainter(values, offset, pal)),
        );
      }),
      HeatLegend(pal: pal),
    ]);
  }
}

class _YearPainter extends CustomPainter {
  _YearPainter(this.values, this.offset, this.pal);
  final List<double?> values;
  final int offset;
  final Pal pal;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 53;
    final gap = max(1.0, cell * 0.15);
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) continue;
      final k = i + offset;
      final col = k ~/ 7, row = k % 7;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(col * cell, row * cell, cell - gap, cell - gap), const Radius.circular(1.5)),
        Paint()..color = pal.seqColor(v),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _YearPainter old) => true;
}

class TimelineSegment {
  const TimelineSegment(this.startHour, this.endHour, this.color, this.tip);
  final double startHour, endHour;
  final Color color;
  final String tip;
}

/// Horizontal day timeline between [fromHour] and [toHour].
class TimelineBar extends StatelessWidget {
  const TimelineBar({super.key, required this.segments, this.fromHour = 6, this.toHour = 24});

  final List<TimelineSegment> segments;
  final double fromHour, toHour;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final span = toHour - fromHour;
    return Column(children: [
      LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            height: 26,
            color: pal.grid,
            child: Stack(children: [
              for (final s in segments)
                if (s.endHour > fromHour && s.startHour < toHour)
                  Positioned(
                    left: (max(s.startHour, fromHour) - fromHour) / span * w,
                    width: max(2.0, (min(s.endHour, toHour) - max(s.startHour, fromHour)) / span * w - 1),
                    top: 0,
                    bottom: 0,
                    child: GestureDetector(onTap: () => _tip(context, s.tip), child: Container(color: s.color)),
                  ),
            ]),
          ),
        );
      }),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var h = fromHour; h <= toHour; h += 3)
            Text(h.round().toString().padLeft(2, '0'), style: TextStyle(fontSize: 10, color: pal.muted)),
        ],
      ),
    ]);
  }
}

/// Two-part 100% bar with legend (e.g. need vs want).
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.aLabel, required this.a, required this.bLabel, required this.b, this.aColor, this.bColor});

  final String aLabel, bLabel;
  final double a, b;
  final Color? aColor, bColor;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final total = a + b;
    final fa = total <= 0 ? 0.0 : a / total;
    final ca = aColor ?? pal.series[0], cb = bColor ?? pal.series[1];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 14,
          child: total <= 0
              ? Container(color: pal.grid)
              : Row(children: [
                  if (fa > 0) Expanded(flex: max(1, (fa * 1000).round()), child: Container(color: ca)),
                  if (fa > 0 && fa < 1) Container(width: 2, color: pal.card),
                  if (fa < 1) Expanded(flex: max(1, ((1 - fa) * 1000).round()), child: Container(color: cb)),
                ]),
        ),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 14, children: [
        _legendDot(ca, '$aLabel ${(fa * 100).round()}%', pal),
        _legendDot(cb, '$bLabel ${total <= 0 ? 0 : ((1 - fa) * 100).round()}%', pal),
      ]),
    ]);
  }

  Widget _legendDot(Color c, String t, Pal pal) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(t, style: TextStyle(fontSize: 12, color: pal.text2)),
      ]);
}
