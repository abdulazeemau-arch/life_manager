import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../domain/scoring.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import 'activity_editor.dart';

/// Everything a row needs to render one activity for a given date.
class ActivityRowData {
  ActivityRowData({
    required this.activity,
    required this.areaIcon,
    required this.logDate,
    required this.value,
    required this.done,
    required this.streak,
    required this.meta,
    this.doneDate,
    this.overdue = false,
  });

  final UserActivity activity;
  final String areaIcon;
  final DateTime logDate;
  final double? value;
  final bool done;
  final int streak;
  final String meta;
  final DateTime? doneDate;
  final bool overdue;
}

String _targetText(UserActivity a) {
  final t = a.target;
  if (t == null || a.inputType == InputType.checkbox || a.inputType == InputType.rating) return '';
  return 'Target ${formatValue(t, a.unit)}';
}

/// Builds row data for [a] as seen on [date].
ActivityRowData buildRowData(UserActivity a, String areaIcon, LogIndex logs, DateTime date, {int weekStart = DateTime.monday}) {
  final t = today();
  final s = streak(a, logs, t, weekStartDay: weekStart);
  final streakText = s > 0 ? '🔥 $s${a.frequency == Freq.daily ? 'd' : a.frequency == Freq.weekly ? 'w' : a.frequency == Freq.monthly ? 'mo' : 'y'}' : '';
  switch (a.frequency) {
    case Freq.weekly:
      {
        final (ws, we) = currentPeriodOf(a, date, weekStartDay: weekStart);
        final cnt = logs.doneCount(a, ws, we.isAfter(date) ? date : we);
        final times = max(1, a.timesPerPeriod);
        final v = logs.value(a.id!, date);
        return ActivityRowData(
          activity: a,
          areaIcon: areaIcon,
          logDate: date,
          value: v,
          done: v != null && isLogDone(a, v),
          streak: s,
          meta: ['$cnt/$times this week', if (cnt >= times) '✓ week done', if (streakText.isNotEmpty) streakText].join(' · '),
        );
      }
    case Freq.monthly:
    case Freq.yearly:
      {
        final (ps, pe) = currentPeriodOf(a, date);
        DateTime? doneDate;
        double? doneValue;
        logs.of(a.id!).forEach((d, v) {
          final dd = parseYmd(d);
          if (!dd.isBefore(ps) && !dd.isAfter(pe) && isLogDone(a, v) && (doneDate == null || dd.isBefore(doneDate!))) {
            doneDate = dd;
            doneValue = v;
          }
        });
        final due = dueDateOf(a, date)!;
        final overdue = doneDate == null && t.isAfter(due);
        final meta = doneDate != null
            ? 'Done ${fmtMonthDay(doneDate!)}${doneValue != null && a.inputType != InputType.checkbox ? ' · ${formatValue(doneValue!, a.unit)}' : ''}'
            : '${overdue ? 'Overdue · was due' : 'Due'} ${fmtMonthDay(due)}${a.frequency == Freq.yearly && due.year != t.year ? ', ${due.year}' : ''}';
        return ActivityRowData(
          activity: a,
          areaIcon: areaIcon,
          logDate: date,
          value: doneValue,
          done: doneDate != null,
          streak: s,
          meta: [meta, if (streakText.isNotEmpty) streakText].join(' · '),
          doneDate: doneDate,
          overdue: overdue,
        );
      }
    default:
      {
        final v = logs.value(a.id!, date);
        return ActivityRowData(
          activity: a,
          areaIcon: areaIcon,
          logDate: date,
          value: v,
          done: v != null && isLogDone(a, v),
          streak: s,
          meta: [_targetText(a), if (streakText.isNotEmpty) streakText].where((x) => x.isNotEmpty).join(' · '),
        );
      }
  }
}

/// One activity with the right input control for its type.
class ActivityRow extends ConsumerWidget {
  const ActivityRow(this.data, {super.key});

  final ActivityRowData data;

  Future<void> _set(WidgetRef ref, double? v, {String? note}) async {
    await ref.read(reposProvider).activities.setLog(data.activity, data.logDate, v, note: note);
    await afterChange(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pal = Pal.of(context);
    final a = data.activity;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ActivityEditorScreen(activity: a))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          EmojiAvatar(data.areaIcon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                a.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  decoration: data.done && a.inputType == InputType.checkbox ? TextDecoration.lineThrough : null,
                  color: data.done && a.inputType == InputType.checkbox ? pal.muted : null,
                ),
              ),
              if (data.meta.isNotEmpty)
                Text(data.meta, style: TextStyle(fontSize: 12, color: data.overdue ? Pal.critical : pal.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          _control(context, ref, pal),
        ]),
      ),
    );
  }

  Widget _control(BuildContext context, WidgetRef ref, Pal pal) {
    final a = data.activity;
    final isPeriodic = a.frequency == Freq.monthly || a.frequency == Freq.yearly;

    // Monthly / yearly: a check that marks the period done (or undoes it).
    if (isPeriodic && (a.inputType == InputType.checkbox || data.done)) {
      return _CheckCircle(
        done: data.done,
        onTap: () async {
          if (data.done && data.doneDate != null) {
            await ref.read(reposProvider).activities.setLog(a, data.doneDate!, null);
            await afterChange(ref);
          } else if (a.inputType == InputType.checkbox) {
            await _set(ref, 1);
          }
        },
      );
    }

    switch (a.inputType) {
      case InputType.checkbox:
        return _CheckCircle(done: data.done, onTap: () => _set(ref, data.done ? null : 1));
      case InputType.rating:
        return Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            GestureDetector(
              onTap: () => _set(ref, (data.value ?? 0) == i ? null : i.toDouble()),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Opacity(opacity: i <= (data.value ?? 0) ? 1.0 : 0.25, child: const Text('⭐', style: TextStyle(fontSize: 18))),
              ),
            ),
        ]);
      case InputType.number:
        final target = a.target;
        if (target != null && target <= 20 && !isPeriodic) {
          final v = data.value ?? 0;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            _RoundBtn(icon: Icons.remove, onTap: v <= 0 ? null : () => _set(ref, v - 1 <= 0 ? null : v - 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('${formatNum(v)}/${formatNum(target)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: data.done ? pal.up : null, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            _RoundBtn(icon: Icons.add, onTap: () => _set(ref, v + 1)),
          ]);
        }
        return _valueButton(context, ref, pal);
      default:
        return _valueButton(context, ref, pal);
    }
  }

  Widget _valueButton(BuildContext context, WidgetRef ref, Pal pal) {
    final a = data.activity;
    final v = data.value;
    final label = v == null
        ? 'Log'
        : a.inputType == InputType.text
            ? '✓ Note'
            : a.inputType == InputType.money
                ? formatMoney((v * 100).round(), ref.read(currencyProvider))
                : formatValue(v, a.unit);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        foregroundColor: data.done ? pal.up : pal.accent,
        side: BorderSide(color: data.done ? pal.up : pal.border),
      ),
      onPressed: () async {
        if (a.inputType == InputType.text) {
          final note = await promptText(context, a.title, hint: 'Write a short note');
          if (note == null) return;
          await _set(ref, note.trim().isEmpty ? null : 1, note: note.trim());
          return;
        }
        final r = await showNumberDialog(context, a.title, initial: v, unit: a.inputType == InputType.money ? ref.read(currencyProvider) : a.unit);
        if (r == null) return;
        await _set(ref, r.clear ? null : r.value);
      },
      child: Text(label + (data.done && v != null && a.inputType != InputType.text ? ' ✓' : '')),
    );
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.done, required this.onTap});
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return Semantics(
      button: true,
      checked: done,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? Pal.good : Colors.transparent,
            border: Border.all(color: done ? Pal.good : pal.axis, width: 2),
          ),
          child: done ? const Icon(Icons.check, size: 18, color: Colors.white) : null,
        ),
      ),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    return InkResponse(
      onTap: onTap,
      radius: 20,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pal.border), color: pal.card),
        child: Icon(icon, size: 16, color: onTap == null ? pal.grid : pal.text),
      ),
    );
  }
}

class NumberResult {
  const NumberResult(this.value, {this.clear = false});
  final double? value;
  final bool clear;
}

/// Asks for a number. Returns null on cancel; [NumberResult.clear] when the user clears the log.
Future<NumberResult?> showNumberDialog(BuildContext context, String title, {double? initial, String? unit}) {
  final ctrl = TextEditingController(text: initial == null ? '' : formatNum(initial, maxDecimals: 2).replaceAll(',', ''));
  return showDialog<NumberResult>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        decoration: InputDecoration(suffixText: unit, hintText: '0'),
      ),
      actions: [
        if (initial != null) TextButton(onPressed: () => Navigator.pop(c, const NumberResult(null, clear: true)), child: const Text('Clear')),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(
          onPressed: () {
            final v = double.tryParse(ctrl.text.trim());
            Navigator.pop(c, v == null || v <= 0 ? const NumberResult(null, clear: true) : NumberResult(v));
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
