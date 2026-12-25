import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

/// Weekly review: rate each focus area 1–10 and reflect.
class WeeklyReviewScreen extends ConsumerStatefulWidget {
  const WeeklyReviewScreen({super.key});

  @override
  ConsumerState<WeeklyReviewScreen> createState() => _WeeklyReviewScreenState();
}

class _WeeklyReviewScreenState extends ConsumerState<WeeklyReviewScreen> {
  late DateTime _week;
  final _ratings = <int, int>{};
  final _well = TextEditingController(), _improve = TextEditingController(), _focus = TextEditingController();
  List<LifeArea> _areas = [];
  bool _loading = true;
  bool _existing = false;

  @override
  void initState() {
    super.initState();
    _week = weekStartOf(today(), startWeekday: ref.read(weekStartProvider));
    _load();
  }

  Future<void> _load() async {
    final r = ref.read(reposProvider);
    final areas = (await r.areas.all()).where((a) => a.isFocus).toList();
    final ratings = await r.reviews.ratingsForWeek(_week);
    final prevRatings = await r.reviews.ratingsForWeek(addDays(_week, -7));
    final review = await r.reviews.getReview(_week);
    if (!mounted) return;
    setState(() {
      _areas = areas;
      for (final a in areas) {
        _ratings[a.id] = ratings[a.id] ?? prevRatings[a.id] ?? 5;
      }
      _existing = review != null || ratings.isNotEmpty;
      _well.text = review?.wentWell ?? '';
      _improve.text = review?.toImprove ?? '';
      _focus.text = review?.nextFocus ?? '';
      _loading = false;
    });
  }

  @override
  void dispose() {
    _well.dispose();
    _improve.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final r = ref.read(reposProvider);
    String? txt(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    await r.reviews.saveRatings(_week, _ratings);
    await r.reviews.saveReview(WeeklyReview(weekStart: ymd(_week), wentWell: txt(_well), toImprove: txt(_improve), nextFocus: txt(_focus)));
    await afterChange(ref);
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack(context, _existing ? 'Weekly review updated ✓' : 'Weekly review saved ✓  +50 XP');
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly review')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: pagePadding, children: [
              Text('Week of ${fmtMonthDay(_week)} · rate each area 1–10', style: TextStyle(color: pal.text2)),
              const SizedBox(height: 12),
              AppCard(
                child: Column(children: [
                  if (_areas.isEmpty) const EmptyHint('Choose focus areas in Settings first.'),
                  for (final a in _areas)
                    Column(children: [
                      Row(children: [
                        Expanded(child: Text('${a.icon} ${a.name}', style: const TextStyle(fontSize: 13))),
                        Text('${_ratings[a.id]}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                      Slider(
                        value: (_ratings[a.id] ?? 5).toDouble(),
                        min: 1,
                        max: 10,
                        divisions: 9,
                        label: '${_ratings[a.id]}',
                        semanticFormatterCallback: (v) => '${a.name} ${v.round()} out of 10',
                        onChanged: (v) => setState(() => _ratings[a.id] = v.round()),
                      ),
                    ]),
                ]),
              ),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('✅ What went well?'),
                TextField(controller: _well, minLines: 2, maxLines: 5, textCapitalization: TextCapitalization.sentences),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('🔧 What to improve?'),
                TextField(controller: _improve, minLines: 2, maxLines: 5, textCapitalization: TextCapitalization.sentences),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('🎯 Focus for next week'),
                TextField(controller: _focus, minLines: 2, maxLines: 5, textCapitalization: TextCapitalization.sentences),
              ])),
              FilledButton(onPressed: _save, child: const Text('Save review')),
            ]),
    );
  }
}
