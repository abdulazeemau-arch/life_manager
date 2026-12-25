import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../services/security_service.dart';
import '../../state/providers.dart';

/// PIN / biometric lock. Rendered above the Navigator, so it must not use dialogs or tooltips.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  String? _error;
  bool _biometricsOn = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final sec = SecurityService.instance;
    if (!await sec.hasPin()) {
      _unlock();
      return;
    }
    final settings = await ref.read(reposProvider).profile.settings();
    _biometricsOn = settings['biometrics'] == '1' && await sec.canUseBiometrics();
    if (mounted) setState(() {});
    if (_biometricsOn) await _tryBiometrics();
  }

  Future<void> _tryBiometrics() async {
    if (await SecurityService.instance.authenticateBiometric()) _unlock();
  }

  void _unlock() {
    if (mounted) ref.read(lockedProvider.notifier).state = false;
  }

  Future<void> _key(String k) async {
    if (k == '⌫') {
      setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1));
      return;
    }
    if (_pin.length >= 4) return;
    setState(() {
      _pin += k;
      _error = null;
    });
    if (_pin.length == 4) {
      final ok = await SecurityService.instance.verifyPin(_pin);
      if (ok) {
        _unlock();
      } else if (mounted) {
        setState(() {
          _pin = '';
          _error = 'Wrong PIN. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.of(context);
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', _biometricsOn ? '👆' : '', '0', '⌫'];
    return Material(
      color: pal.page,
      child: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('🔒', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 10),
            Text('Enter PIN', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: pal.text)),
            const SizedBox(height: 4),
            Text(_error ?? (_biometricsOn ? 'or use biometrics' : 'Life Manager is locked'),
                style: TextStyle(color: _error == null ? pal.text2 : Pal.critical)),
            const SizedBox(height: 20),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _pin.length ? pal.text : Colors.transparent,
                    border: Border.all(color: pal.text2, width: 2),
                  ),
                ),
            ]),
            const SizedBox(height: 30),
            SizedBox(
              width: 260,
              child: Wrap(spacing: 22, runSpacing: 16, alignment: WrapAlignment.center, children: [
                for (final k in keys)
                  SizedBox(
                    width: 70,
                    height: 70,
                    child: k.isEmpty
                        ? const SizedBox()
                        : Material(
                            color: pal.card,
                            shape: CircleBorder(side: BorderSide(color: pal.border)),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => k == '👆' ? _tryBiometrics() : _key(k),
                              child: Center(child: Text(k, style: TextStyle(fontSize: 26, color: pal.text))),
                            ),
                          ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
