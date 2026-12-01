import 'package:flutter/material.dart';

import '../data/cycle_store.dart';
import '../services/biometric_service.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Numeric keypad with PIN dots.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.title,
    this.subtitle,
    required this.onCompleted,
    this.footer,
    this.length = 4,
  });

  final String title;
  final String? subtitle;

  /// Return false to show an error and let the user try again.
  final bool Function(String pin) onCompleted;
  final Widget? footer;
  final int length;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _entered = '';
  bool _error = false;

  void _press(String digit) {
    if (_entered.length >= widget.length) return;
    setState(() {
      _entered += digit;
      _error = false;
    });
    if (_entered.length == widget.length) {
      final pin = _entered;
      final ok = widget.onCompleted(pin);
      if (!mounted) return;
      setState(() {
        _entered = '';
        _error = !ok;
      });
    }
  }

  void _backspace() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => SizedBox(
          width: 76,
          height: 76,
          child: Material(
            color: onTap == null ? Colors.transparent : Colors.white,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(
                child: child ??
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        color: BloomColors.plum,
                      ),
                    ),
              ),
            ),
          ),
        );

    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: keys,
          ),
        );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BloomLogo(size: 64, onRose: true),
              const SizedBox(height: 20),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              if (widget.subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  widget.subtitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: BloomColors.muted),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < widget.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      margin: const EdgeInsets.symmetric(horizontal: 9),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _entered.length
                            ? BloomColors.rose
                            : (_error ? const Color(0xFFF7C5D3) : Colors.white),
                        border: Border.all(
                          color: _error ? BloomColors.roseDeep : BloomColors.rose,
                          width: 1.6,
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(
                height: 32,
                child: Center(
                  child: Text(
                    _error ? 'Wrong PIN, try again' : '',
                    style: const TextStyle(
                      color: BloomColors.roseDeep,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              row([for (final d in ['1', '2', '3']) key(d, onTap: () => _press(d))]),
              row([for (final d in ['4', '5', '6']) key(d, onTap: () => _press(d))]),
              row([for (final d in ['7', '8', '9']) key(d, onTap: () => _press(d))]),
              row([
                key(''),
                key('0', onTap: () => _press('0')),
                key(
                  '',
                  onTap: _backspace,
                  child: const Icon(Icons.backspace_outlined, color: BloomColors.plum),
                ),
              ]),
              if (widget.footer != null) ...[
                const SizedBox(height: 12),
                widget.footer!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Covers the whole app with a PIN pad when App Lock is on.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.store, required this.child});

  final CycleStore store;
  final Widget child;

  /// Whether the lock screen is currently covering the app.
  static bool isLocked = false;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  static const _grace = Duration(seconds: 20);

  late bool _locked = widget.store.hasPin;
  DateTime? _backgroundedAt;
  bool _confirmErase = false;
  bool _biometricBusy = false;

  bool get _useBiometric => widget.store.settings.biometricUnlock && widget.store.hasPin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) _promptBiometricSoon();
  }

  void _promptBiometricSoon() {
    if (!_useBiometric) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  Future<void> _tryBiometric() async {
    if (_biometricBusy || !_locked || !_useBiometric) return;
    _biometricBusy = true;
    final ok = await BiometricService.authenticate();
    _biometricBusy = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _backgroundedAt ??= DateTime.now();
        break;
      case AppLifecycleState.resumed:
        final at = _backgroundedAt;
        _backgroundedAt = null;
        if (at != null &&
            widget.store.hasPin &&
            DateTime.now().difference(at) >= _grace) {
          setState(() => _locked = true);
          _promptBiometricSoon();
        }
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final showLock = _locked && widget.store.hasPin;
    LockGate.isLocked = showLock;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (showLock)
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: Material(
                color: BloomColors.blush,
                child: SafeArea(
                  child: _confirmErase ? _eraseView() : _pinView(),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _pinView() => PinPad(
        title: 'Enter your PIN',
        subtitle: 'Bloom is locked to keep your data private',
        onCompleted: (pin) {
          final ok = widget.store.checkPin(pin);
          if (ok) setState(() => _locked = false);
          return ok;
        },
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_useBiometric)
              TextButton.icon(
                onPressed: _tryBiometric,
                icon: const Icon(Icons.fingerprint, size: 28),
                label: const Text('Use fingerprint'),
              ),
            TextButton(
              onPressed: () => setState(() => _confirmErase = true),
              child: const Text('Forgot PIN?'),
            ),
          ],
        ),
      );

  Widget _eraseView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🔒', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 16),
              const Text(
                'Forgot your PIN?',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              const Text(
                'Your data never leaves this phone, so there is no account to '
                'recover it with. The only way to remove a forgotten PIN is to '
                'erase all Bloom data on this device.',
                textAlign: TextAlign.center,
                style: TextStyle(color: BloomColors.muted, height: 1.4),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: BloomColors.roseDeep),
                onPressed: () async {
                  await widget.store.eraseAll();
                  if (!mounted) return;
                  setState(() {
                    _confirmErase = false;
                    _locked = false;
                  });
                },
                child: const Text('Erase all data'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() => _confirmErase = false),
                child: const Text('Back'),
              ),
            ],
          ),
        ),
      );
}

/// Create a new PIN (enter + confirm) or verify the current one.
/// Pops `true` on success.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, this.verifyOnly = false});

  final bool verifyOnly;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  String? _first;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.read(context);
    final Widget pad;
    if (widget.verifyOnly) {
      pad = PinPad(
        key: const ValueKey('verify'),
        title: 'Enter your current PIN',
        onCompleted: (pin) {
          final ok = store.checkPin(pin);
          if (ok) Navigator.of(context).pop(true);
          return ok;
        },
      );
    } else if (_first == null) {
      pad = PinPad(
        key: const ValueKey('create'),
        title: 'Create a 4-digit PIN',
        subtitle: "You'll need it to open Bloom",
        onCompleted: (pin) {
          setState(() => _first = pin);
          return true;
        },
      );
    } else {
      pad = PinPad(
        key: const ValueKey('confirm'),
        title: 'Confirm your PIN',
        footer: TextButton(
          onPressed: () => setState(() => _first = null),
          child: const Text('Start over'),
        ),
        onCompleted: (pin) {
          if (pin != _first) return false;
          store.setPin(pin);
          Navigator.of(context).pop(true);
          return true;
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('App lock')),
      body: SafeArea(child: pad),
    );
  }
}
