import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

const _questions = [
  'Did I take care of my body?',
  'Did I learn something new?',
  'Did I strengthen a relationship?',
  'Did I move closer to my goals?',
  'Did I act according to my values?',
];

/// Daily check-in: mood, energy, stress, sleep, gratitude, Daily 5 Questions and top 3 priorities.
class CheckInScreen extends ConsumerStatefulWidget {
  const CheckInScreen({super.key});

  @override
  ConsumerState<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends ConsumerState<CheckInScreen> {
  final _date = today();
  int? _mood, _energy, _stress;
  double _sleep = 7.5;
  final _gratitude = TextEditingController();
  final List<int?> _answers = List<int?>.filled(5, null);
  final _prio = List.generate(3, (_) => TextEditingController());
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = ref.read(reposProvider);
    final ci = await r.checkIns.get(_date);
    final pr = await r.priorities.forDate(_date);
    if (!mounted) return;
    setState(() {
      if (ci != null) {
        _mood = ci.mood;
        _energy = ci.energy;
        _stress = ci.stress;
        _sleep = ci.sleepHours ?? _sleep;
        _gratitude.text = ci.gratitude ?? '';
        for (var i = 0; i < 5; i++) {
          _answers[i] = ci.answers[i];
        }
      }
      for (var i = 0; i < pr.length && i < 3; i++) {
        _prio[i].text = pr[i].title;
      }
      _loading = false;
    });
  }

  @override
  void dispose() {
    _gratitude.dispose();
    for (final c in _prio) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final r = ref.read(reposProvider);
    final isNew = await r.checkIns.get(_date) == null;
    await r.checkIns.save(CheckIn(
      date: ymd(_date),
      mood: _mood,
      energy: _energy,
      stress: _stress,
      sleepHours: _sleep,
      gratitude: _gratitude.text.trim().isEmpty ? null : _gratitude.text.trim(),
      answers: List<int?>.from(_answers),
    ));
    await r.priorities.replaceForDate(_date, [for (final c in _prio) c.text]);
    // Also log a followed "Sleep" activity, if any.
    final acts = await r.activities.activities(activeOnly: true);
    final sleepAct = acts.where((a) => a.unit == 'h' && a.title.toLowerCase().contains('sleep')).firstOrNull;
    if (sleepAct != null) await r.activities.setLog(sleepAct, _date, _sleep);
    await afterChange(ref);
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack(context, isNew ? 'Check-in saved ✓  +20 XP' : 'Check-in updated ✓');
  }

  Widget _emojiRow(List<String> emojis, int? value, ValueChanged<int> onPick, String label) {
    final pal = Pal.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < emojis.length; i++)
          Semantics(
            label: '$label ${i + 1} of 5',
            selected: value == i + 1,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onPick(i + 1),
              child: Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: value == i + 1 ? pal.accentSoft : pal.card,
                  border: Border.all(color: value == i + 1 ? pal.accent : pal.border, width: value == i + 1 ? 2 : 1),
                ),
                child: Text(emojis[i], style: const TextStyle(fontSize: 26)),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Daily check-in')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: pagePadding, children: [
              Text('${fmtDayLong(_date)} · about 60 seconds', style: TextStyle(color: pal.text2)),
              const SizedBox(height: 12),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader("How's your mood?"),
                _emojiRow(const ['😞', '😕', '😐', '🙂', '😄'], _mood, (v) => setState(() => _mood = v), 'Mood'),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('Energy'),
                _emojiRow(const ['🪫', '😴', '🙂', '💪', '⚡'], _energy, (v) => setState(() => _energy = v), 'Energy'),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('Stress'),
                _emojiRow(const ['😌', '🙂', '😐', '😣', '🤯'], _stress, (v) => setState(() => _stress = v), 'Stress'),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CardHeader('😴 Sleep', subtitle: '${formatNum(_sleep)} hours'),
                Slider(value: _sleep, min: 3, max: 12, divisions: 18, label: '${formatNum(_sleep)} h', onChanged: (v) => setState(() => _sleep = v)),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader("🙏 One thing I'm grateful for"),
                TextField(controller: _gratitude, decoration: const InputDecoration(hintText: 'e.g. A long call with my brother'), textCapitalization: TextCapitalization.sentences),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader('Daily 5 Questions'),
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text(_questions[i], style: const TextStyle(fontSize: 13))),
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        emptySelectionAllowed: true,
                        segments: const [ButtonSegment(value: 1, label: Text('Yes')), ButtonSegment(value: 0, label: Text('No'))],
                        selected: {if (_answers[i] != null) _answers[i]!},
                        onSelectionChanged: (s) => setState(() => _answers[i] = s.isEmpty ? null : s.first),
                      ),
                    ]),
                  ),
              ])),
              AppCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CardHeader("Today's top 3 priorities"),
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(controller: _prio[i], decoration: InputDecoration(hintText: 'Priority ${i + 1}'), textCapitalization: TextCapitalization.sentences),
                  ),
              ])),
              FilledButton(onPressed: _save, child: const Text('Save check-in')),
            ]),
    );
  }
}
