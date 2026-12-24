import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

final ValueNotifier<bool> appLockEnabled = ValueNotifier<bool>(false);

class AppLockGate extends StatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate>
    with WidgetsBindingObserver {
  static const _settingKey = 'app_lock_enabled';
  static const _storage = FlutterSecureStorage();

  final LocalAuthentication _authentication = LocalAuthentication();
  bool _enabled = false;
  bool _unlocked = false;
  bool _loading = true;
  bool _authenticating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appLockEnabled.addListener(_onSettingChanged);
    _loadSetting();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    appLockEnabled.removeListener(_onSettingChanged);
    super.dispose();
  }

  Future<void> _loadSetting() async {
    try {
      final enabled = await _storage.read(key: _settingKey) == 'true';
      if (!mounted) return;
      appLockEnabled.value = enabled;
      setState(() {
        _enabled = enabled;
        _loading = false;
        _unlocked = !enabled;
      });
      if (enabled) await _authenticate();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'অ্যাপ লক সেটিংস পড়া যায়নি: $error';
      });
    }
  }

  void _onSettingChanged() {
    if (!mounted) return;
    final enabled = appLockEnabled.value;
    setState(() {
      _enabled = enabled;
      if (!enabled) {
        _unlocked = true;
        _error = null;
      }
    });
    if (enabled && !_unlocked) _authenticate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_enabled || _authenticating) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(() => _unlocked = false);
    } else if (state == AppLifecycleState.resumed && !_unlocked) {
      _authenticate();
    }
  }

  Future<void> _authenticate() async {
    if (_authenticating || !_enabled || !mounted) return;
    setState(() {
      _authenticating = true;
      _error = null;
    });
    try {
      final authenticated = await _authentication.authenticate(
        localizedReason: 'হিসাব BD খুলতে ডিভাইসের লক দিয়ে পরিচয় নিশ্চিত করুন',
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      if (!mounted) return;
      setState(() {
        _unlocked = authenticated;
        if (!authenticated) _error = 'পরিচয় নিশ্চিত হয়নি। আবার চেষ্টা করুন।';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'অথেন্টিকেশন সম্পন্ন হয়নি: $error');
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Material(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_enabled && !_unlocked) {
      return Material(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 56),
                const SizedBox(height: 16),
                const Text('হিসাব BD লক করা আছে',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                const Text('আপনার ডিভাইসের PIN, প্যাটার্ন বা বায়োমেট্রিক দিয়ে খুলুন।',
                    textAlign: TextAlign.center),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _authenticating ? null : _authenticate,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(_authenticating ? 'যাচাই হচ্ছে…' : 'আবার চেষ্টা করুন'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return widget.child;
  }
}
