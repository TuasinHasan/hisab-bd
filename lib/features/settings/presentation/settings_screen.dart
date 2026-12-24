import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../../core/database/app_database_provider.dart';
import '../../../core/security/app_lock_gate.dart';
import '../../backup/data/backup_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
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
    try {
      final enabled = await _storage.read(key: _settingKey) == 'true';
      if (!mounted) return;
      setState(() {
        _enabled = enabled;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _loading = false);
        _message('সেটিংস পড়া যায়নি: $error');
      }
    }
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

  Future<(String, String)?> _askNewBackupPassphrase() async {
    final password = TextEditingController();
    final confirmation = TextEditingController();
    final key = GlobalKey<FormState>();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ব্যাকআপ পাসওয়ার্ড'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'পাসওয়ার্ড (কমপক্ষে ১০ অক্ষর)'),
                validator: (value) => (value ?? '').trim().length < 10
                    ? 'কমপক্ষে ১০ অক্ষর লিখুন'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmation,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'পাসওয়ার্ড নিশ্চিত করুন'),
                validator: (value) => value != password.text
                    ? 'দুটি পাসওয়ার্ড মিলছে না'
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, (password.text, confirmation.text));
              }
            },
            child: const Text('ব্যাকআপ তৈরি'),
          ),
        ],
      ),
    );
    password.dispose();
    confirmation.dispose();
    return result;
  }

  Future<String?> _askRestorePassphrase() async {
    final password = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ব্যাকআপ খুলুন'),
        content: TextField(
          controller: password,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'ব্যাকআপ পাসওয়ার্ড'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, password.text),
            child: const Text('চালিয়ে যান'),
          ),
        ],
      ),
    );
    password.dispose();
    return result;
  }

  Future<void> _createBackup() async {
    if (_saving) return;
    final credentials = await _askNewBackupPassphrase();
    if (credentials == null || !mounted) return;
    setState(() => _saving = true);
    try {
      await BackupService(ref.read(appDatabaseProvider))
          .createEncryptedBackup(credentials.$1);
      if (mounted) _message('এনক্রিপ্টেড ব্যাকআপ শেয়ার করার জন্য প্রস্তুত হয়েছে');
    } catch (error) {
      if (mounted) _message('ব্যাকআপ তৈরি করা যায়নি: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ব্যাকআপ রিস্টোর'),
        content: const Text(
          'রিস্টোর করলে বর্তমান হিসাব নির্বাচিত ব্যাকআপের ডেটা দিয়ে প্রতিস্থাপিত হবে। আগে বর্তমান ডেটার ব্যাকআপ রাখুন।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('আমি বুঝেছি'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final passphrase = await _askRestorePassphrase();
    if (passphrase == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final restored = await BackupService(ref.read(appDatabaseProvider))
          .restoreEncryptedBackup(passphrase);
      if (restored && mounted) {
        ref.invalidate(appDatabaseProvider);
        _message('ব্যাকআপ রিস্টোর হয়েছে। ডেটাবেজ পুনরায় চালু হচ্ছে।');
      }
    } catch (error) {
      ref.invalidate(appDatabaseProvider);
      if (mounted) _message('ব্যাকআপ রিস্টোর করা যায়নি: $error');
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
          const Divider(),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('এনক্রিপ্টেড ব্যাকআপ তৈরি'),
            subtitle: const Text('পাসওয়ার্ড দিয়ে সুরক্ষিত ব্যাকআপ ফাইল তৈরি ও শেয়ার করুন'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _saving ? null : _createBackup,
          ),
          ListTile(
            leading: const Icon(Icons.restore_outlined),
            title: const Text('ব্যাকআপ রিস্টোর'),
            subtitle: const Text('আগের হিসাব এনক্রিপ্টেড ব্যাকআপ থেকে ফিরিয়ে আনুন'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _saving ? null : _restoreBackup,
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
