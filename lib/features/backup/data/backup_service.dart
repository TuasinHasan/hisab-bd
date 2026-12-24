import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../core/database/app_database.dart';

class BackupService {
  BackupService(this.db);

  final AppDatabase db;

  static const _keyName = 'hisab_bd_database_key_v1';
  static const _storage = FlutterSecureStorage();
  static const _magic = 'HISABBD1';

  static final _cipher = AesGcm.with256bits();
  static final _kdf = Argon2id(
    memory: 32 * 1024,
    iterations: 3,
    parallelism: 1,
    hashLength: 32,
  );

  Future<void> createEncryptedBackup(String passphrase) async {
    _validatePassphrase(passphrase);
    final checkpoint = await db.customSelect('PRAGMA wal_checkpoint(TRUNCATE)').getSingle();
    if (checkpoint.read<int>('busy') != 0) {
      throw StateError('ডেটাবেজ ব্যস্ত আছে। কিছুক্ষণ পর আবার ব্যাকআপ নিন।');
    }

    final directory = await getApplicationDocumentsDirectory();
    final databaseFile = File('${directory.path}/hisab_bd_encrypted.sqlite');
    if (!await databaseFile.exists()) {
      throw StateError('লোকাল ডেটাবেজ পাওয়া যায়নি।');
    }
    final databaseKey = await _storage.read(key: _keyName);
    if (databaseKey == null) {
      throw StateError('ডেটাবেজ এনক্রিপশন কী পাওয়া যায়নি।');
    }

    final payload = utf8.encode(jsonEncode({
      'version': 1,
      'createdAtUtc': DateTime.now().toUtc().toIso8601String(),
      'databaseKey': databaseKey,
      'databaseBytes': base64Encode(await databaseFile.readAsBytes()),
    }));

    final salt = _randomBytes(16);
    final secretKey = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final encrypted = await _cipher.encrypt(payload, secretKey: secretKey);
    final backupBytes = <int>[
      ...utf8.encode(_magic),
      ...salt,
      ...encrypted.concatenation(),
    ];

    final tempDirectory = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final backupFile = File(
      '${tempDirectory.path}/hisab_bd_backup_$timestamp.hisabbackup',
    );
    await backupFile.writeAsBytes(backupBytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        title: 'হিসাব BD এনক্রিপ্টেড ব্যাকআপ',
        files: [XFile(backupFile.path)],
      ),
    );
  }

  Future<bool> restoreEncryptedBackup(String passphrase) async {
    _validatePassphrase(passphrase);
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['hisabbackup'],
    );
    if (picked == null) return false;

    final packageBytes = await picked.readAsBytes();
    if (packageBytes.length > 200 * 1024 * 1024) {
      throw const FormatException('ব্যাকআপ ফাইলটি অনুমোদিত আকারের চেয়ে বড়।');
    }
    final magicBytes = utf8.encode(_magic);
    final headerLength = magicBytes.length + 16;
    if (packageBytes.length <= headerLength + _cipher.nonceLength + 16 ||
        !_startsWith(packageBytes, magicBytes)) {
      throw const FormatException('ব্যাকআপ ফাইলটি সঠিক নয়।');
    }

    final salt = packageBytes.sublist(magicBytes.length, headerLength);
    final encryptedBox = SecretBox.fromConcatenation(
      packageBytes.sublist(headerLength),
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    final secretKey = await _kdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final clearBytes = await _cipher.decrypt(
      encryptedBox,
      secretKey: secretKey,
    );
    final decoded = jsonDecode(utf8.decode(clearBytes));
    if (decoded is! Map<String, dynamic> || decoded['version'] != 1) {
      throw const FormatException('এই ব্যাকআপ সংস্করণ সমর্থিত নয়।');
    }

    final databaseKey = decoded['databaseKey'];
    final encodedDatabase = decoded['databaseBytes'];
    if (databaseKey is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(databaseKey) ||
        encodedDatabase is! String) {
      throw const FormatException('ব্যাকআপের ডেটা অসম্পূর্ণ বা ক্ষতিগ্রস্ত।');
    }
    final databaseBytes = base64Decode(encodedDatabase);
    final directory = await getApplicationDocumentsDirectory();
    final candidate = File('${directory.path}/hisab_bd_restore_candidate.sqlite');
    if (await candidate.exists()) await candidate.delete();
    await candidate.writeAsBytes(databaseBytes, flush: true);

    try {
      _verifyEncryptedDatabase(candidate, databaseKey, db.schemaVersion);
    } catch (_) {
      if (await candidate.exists()) await candidate.delete();
      rethrow;
    }

    final current = File('${directory.path}/hisab_bd_encrypted.sqlite');
    final rollback = File('${directory.path}/hisab_bd_restore_rollback.sqlite');
    final previousKey = await _storage.read(key: _keyName);
    await db.close();

    try {
      if (await rollback.exists()) await rollback.delete();
      if (await current.exists()) await current.rename(rollback.path);
      await candidate.rename(current.path);
      await _storage.write(key: _keyName, value: databaseKey);
      if (await rollback.exists()) await rollback.delete();
      return true;
    } catch (_) {
      if (await current.exists()) await current.delete();
      if (await rollback.exists()) await rollback.rename(current.path);
      if (previousKey == null) {
        await _storage.delete(key: _keyName);
      } else {
        await _storage.write(key: _keyName, value: previousKey);
      }
      rethrow;
    } finally {
      if (await candidate.exists()) await candidate.delete();
    }
  }

  void _verifyEncryptedDatabase(File file, String key, int currentSchemaVersion) {
    final database = sqlite.sqlite3.open(file.path);
    try {
      if (database.select('PRAGMA cipher;').isEmpty) {
        throw StateError('Encrypted SQLite support is unavailable.');
      }
      database.execute("PRAGMA key = '$key';");
      final version = database.select('PRAGMA user_version').first['user_version'] as int;
      if (version > currentSchemaVersion) {
        throw const FormatException('এই ব্যাকআপটি অ্যাপের বর্তমান সংস্করণের চেয়ে নতুন।');
      }
      final tables = database.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = tables.map((row) => row['name'] as String).toSet();
      if (!names.containsAll({
        'ledger_accounts',
        'journal_entries',
        'postings',
      })) {
        throw const FormatException('ব্যাকআপে প্রয়োজনীয় ডেটাবেজ টেবিল নেই।');
      }
    } finally {
      database.close();
    }
  }

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  bool _startsWith(List<int> value, List<int> prefix) {
    if (value.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (value[i] != prefix[i]) return false;
    }
    return true;
  }

  void _validatePassphrase(String passphrase) {
    if (passphrase.trim().length < 10 || passphrase.length > 1024) {
      throw ArgumentError('ব্যাকআপ পাসওয়ার্ড কমপক্ষে ১০ অক্ষরের হতে হবে।');
    }
  }
}
