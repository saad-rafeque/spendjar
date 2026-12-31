import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/brand.dart';
import '../core/theme.dart';
import '../services/native.dart';
import '../state/app_state.dart';

/// Covers the whole app until the owner unlocks it, when app lock is on: at
/// start, and after more than [grace] away. The short grace lets the user pick
/// a file or share a backup without unlocking again.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  static const grace = Duration(seconds: 30);

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  late final AppState _app = AppScope.read(context);
  late bool _locked = _app.settings.appLock;
  bool _asking = false;
  DateTime? _left;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_locked) return;
    Native.hideInRecents(true).catchError((Object e) => debugPrint('hiding in recents failed: $e'));
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_asking) _left = DateTime.now();
    if (state != AppLifecycleState.resumed) return;
    final left = _left;
    _left = null;
    if (left == null || _asking || !_app.settings.appLock) return;
    final away = DateTime.now().difference(left);
    // Negative: the clock was turned back.
    if (!_locked && !away.isNegative && away <= LockGate.grace) return;
    setState(() => _locked = true);
    _unlock();
  }

  Future<void> _unlock() async {
    if (_asking || !mounted) return;
    _asking = true;
    var ok = false;
    try {
      ok = await Native.unlock('Unlock $appName');
    } catch (e) {
      debugPrint('unlock failed: $e');
    }
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        excluding: _locked,
        child: ExcludeFocus(excluding: _locked, child: widget.child),
      ),
      if (_locked)
        Backdrop(
          child: Material(
            type: MaterialType.transparency,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(gutter),
                  child: Column(
                    children: [
                      Icon(LucideIcons.lock, size: 36, color: context.palette.textMuted),
                      const SizedBox(height: 18),
                      Text('$appName is locked', style: context.text.titleLarge, textAlign: TextAlign.center),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _unlock,
                        style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
                        child: const Text('Unlock'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
