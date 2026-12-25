import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../services/notification_service.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

/// 4 steps: welcome → name & currency → focus areas → suggested activities. No account.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  final _name = TextEditingController();
  String _currency = 'USD';
  final Set<String> _focus = {'health', 'learning', 'finance', 'relationships'};

  /// Selected template ids.
  final Set<int> _picked = {};
  List<ActivityTemplate> _templates = [];
  Map<int, String> _areaKeyById = {};
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    final r = ref.read(reposProvider);
    final areas = await r.areas.all();
    final all = await r.activities.templates();
    _areaKeyById = {for (final a in areas) a.id: a.key};
    final focusIds = areas.where((a) => _focus.contains(a.key)).map((a) => a.id).toSet();
    final list = all.where((t) => focusIds.contains(t.areaId)).toList();
    // Preselect the first two daily suggestions of each focus area.
    final picked = <int>{};
    for (final id in focusIds) {
      picked.addAll(list.where((t) => t.areaId == id && t.frequency == Freq.daily).take(2).map((t) => t.id));
    }
    setState(() {
      _templates = list;
      _picked
        ..clear()
        ..addAll(picked);
    });
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    final r = ref.read(reposProvider);
    await r.profile.save(Profile(
      name: _name.text.trim().isEmpty ? 'Friend' : _name.text.trim(),
      currency: _currency,
      coreValues: const [],
      createdAt: DateTime.now(),
    ));
    await r.areas.setFocusKeys(_focus);
    for (final t in _templates.where((t) => _picked.contains(t.id))) {
      await r.activities.add(t.toUserActivity());
    }
    await r.profile.setSetting('reminders', '1');
    await r.profile.setSetting('checkin_time', '20:00');
    await r.profile.setSetting('week_start', '${DateTime.monday}');
    await r.profile.setSetting('theme', 'system');
    await NotificationService.instance.requestPermission();
    await afterChange(ref, reschedule: true);
  }

  Widget _dots() {
    final pal = Pal.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 24,
            height: 4,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(color: i <= _step ? pal.accent : pal.grid, borderRadius: BorderRadius.circular(2)),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final areas = ref.watch(areasProvider).valueOrNull ?? const <LifeArea>[];
    Widget body;
    String cta;
    VoidCallback? next;
    switch (_step) {
      case 0:
        body = Column(children: [
          const SizedBox(height: 60),
          const Text('🌱', style: TextStyle(fontSize: 80)),
          const SizedBox(height: 12),
          const Text('Life Manager', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            'Grow a little every day across all areas of your life: health, mind, money, time and more.',
            textAlign: TextAlign.center,
            style: TextStyle(color: pal.text2, fontSize: 15),
          ),
          const SizedBox(height: 18),
          const Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            Chip(label: Text('🔒 Private')),
            Chip(label: Text('📴 Works offline')),
            Chip(label: Text('👤 No account')),
          ]),
        ]);
        cta = 'Get started';
        next = () => setState(() => _step = 1);
      case 1:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _dots(),
          const Text('About you', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Your name'), textCapitalization: TextCapitalization.words),
          const SizedBox(height: 12),
          LabeledDropdown<String>(
            label: 'Currency',
            value: _currency,
            items: {for (final e in currencies.entries) e.key: '${e.key}  ${e.value.trim()}'},
            onChanged: (v) => setState(() => _currency = v),
          ),
          Text('Your data stays on this device only.', style: TextStyle(fontSize: 12, color: pal.muted)),
        ]);
        cta = 'Continue';
        next = () => setState(() => _step = 2);
      case 2:
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _dots(),
          const Text('Pick your focus areas', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          Text('Start with 3–5. You can change this anytime.', style: TextStyle(color: pal.text2)),
          const SizedBox(height: 14),
          TileGrid(children: [
            for (final a in areas)
              AppCard(
                margin: EdgeInsets.zero,
                color: _focus.contains(a.key) ? pal.accentSoft : null,
                onTap: () => setState(() => _focus.contains(a.key) ? _focus.remove(a.key) : _focus.add(a.key)),
                child: Row(children: [
                  Text(a.icon, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(a.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                  if (_focus.contains(a.key)) Icon(Icons.check_circle, color: pal.accent, size: 18),
                ]),
              ),
          ]),
        ]);
        cta = 'Continue (${_focus.length} selected)';
        next = _focus.isEmpty
            ? null
            : () async {
                await _loadTemplates();
                setState(() => _step = 3);
              };
      default:
        final byArea = <int, List<ActivityTemplate>>{};
        for (final t in _templates) {
          byArea.putIfAbsent(t.areaId, () => []).add(t);
        }
        final areaById = {for (final a in areas) a.id: a};
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _dots(),
          const Text('Suggested activities', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          Text('Tap to follow. You can edit targets and add more later.', style: TextStyle(color: pal.text2)),
          const SizedBox(height: 14),
          for (final e in byArea.entries)
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CardHeader('${areaById[e.key]?.icon ?? ''} ${areaById[e.key]?.name ?? _areaKeyById[e.key] ?? ''}'),
                for (final t in e.value)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _picked.contains(t.id),
                    title: Text(t.title),
                    subtitle: Text(
                      '${t.frequency[0].toUpperCase()}${t.frequency.substring(1)}${t.defaultTarget == null ? '' : ' · ${formatValue(t.defaultTarget!, t.unit)}'}',
                      style: TextStyle(fontSize: 11, color: pal.muted),
                    ),
                    onChanged: (v) => setState(() => v == true ? _picked.add(t.id) : _picked.remove(t.id)),
                  ),
              ]),
            ),
        ]);
        cta = _saving ? 'Setting up…' : 'Finish setup (${_picked.length} activities)';
        next = _saving ? null : _finish;
    }
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          if (_step > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step--)),
            ),
          Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), child: body)),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: FilledButton(onPressed: next, child: Text(cta))),
        ]),
      ),
    );
  }
}
