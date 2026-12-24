import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../../core/security/app_lock_gate.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _settingKey = 'app_lock_enabled';
  static const _storage = FlutterSecureStorage();
  final LocalAuthentication _authentication = LocalAuthentication();

  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSetting();
  }

  Future<void> _loadSetting() async {
    final enabled = await _storage.read(key: _settingKey) == 'true';
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _loading = false;
    });
  }

  Future<void> _changeLock(bool enabled) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (enabled) {
        final supported = await _authentication.isDeviceSupported();
        if (!supported) {
          _message('ডিভাইসে PIN, প্যাটার্ন বা বায়োমেট্রিক লক সেটআপ নেই।');
          return;
        }
        final authenticated = await _authentication.authenticate(
          localizedReason: 'হিসাব BD অ্যাপ লক চালু করতে পরিচয় নিশ্চিত করুন',
          biometricOnly: false,
          persistAcrossBackgrounding: true,
        );
        if (!authenticated) return;
        await _storage.write(key: _settingKey, value: 'true');
        appLockEnabled.value = true;
      } else {
        await _storage.delete(key: _settingKey);
        appLockEnabled.value = false;
      }
      if (mounted) setState(() => _enabled = enabled);
      if (mounted) _message(enabled ? 'অ্যাপ লক চালু হয়েছে' : 'অ্যাপ লক বন্ধ হয়েছে');
    } catch (error) {
      if (mounted) _message('সেটিং পরিবর্তন করা যায়নি: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('সেটিংস')),
      body: ListView(
        children: [
          SwitchListTile(
            value: _enabled,
            onChanged: _loading || _saving ? null : _changeLock,
            secondary: const Icon(Icons.lock_outline),
            title: const Text('অ্যাপ লক'),
            subtitle: const Text('ডিভাইসের PIN, প্যাটার্ন বা বায়োমেট্রিক দিয়ে হিসাব সুরক্ষিত রাখুন'),
          ),
          if (_loading || _saving)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(),
            ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.security_outlined),
            title: Text('ডেটা সুরক্ষা'),
            subtitle: Text('লোকাল ডেটাবেজ ডিভাইস-সুরক্ষিত কী দিয়ে এনক্রিপ্ট করা হয়।'),
          ),
        ],
      ),
    );
  }
}
