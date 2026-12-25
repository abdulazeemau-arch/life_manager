import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app/theme.dart';
import 'package:life_manager/shared/charts.dart';
import 'package:life_manager/shared/widgets.dart';

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
      theme: buildTheme(brightness),
      home: Scaffold(body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16), child: child))),
    );

void main() {
  testWidgets('charts render in light and dark themes', (tester) async {
    for (final b in Brightness.values) {
      await tester.pumpWidget(_wrap(
        const Column(children: [
          RadarChart(values: [7.5, 6.8, 8.2, 7.0, 6.2], labels: ['💪', '🧠', '🕊️', '📚', '❤️']),
          BarChart(values: [3, 5, 0, 8], labels: ['Jan', 'Feb', 'Mar', 'Apr']),
          LineChart(values: [1, null, 3, 4], labels: ['a', 'b', 'c', 'd']),
          RingChart(fraction: 0.67),
          DonutWithLegend(segments: [DonutSegment('Food', 520, Colors.blue), DonutSegment('Bills', 650, Colors.orange)], center: r'$1,170'),
          SplitBar(aLabel: 'Needs', a: 72, bLabel: 'Wants', b: 28),
        ]),
        brightness: b,
      ));
      expect(find.text('67%'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
    }
  });

  testWidgets('bar chart shows the tapped value', (tester) async {
    await tester.pumpWidget(_wrap(SizedBox(width: 300, child: BarChart(values: const [3, 5], labels: const ['Jan', 'Feb'], format: (v) => '${v.round()} days'))));
    final paint = find.descendant(of: find.byType(BarChart), matching: find.byType(CustomPaint));
    await tester.tapAt(tester.getTopLeft(paint) + const Offset(220, 60));
    await tester.pump();
    expect(find.text('Feb: 5 days'), findsOneWidget);
  });

  testWidgets('status pill always shows an icon and a label', (tester) async {
    await tester.pumpWidget(_wrap(const StatusPill(StatusKind.warning, 'Near limit')));
    expect(find.text('⚠️ Near limit'), findsOneWidget);
  });
}
