import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'tables/app_settings.dart';
import 'tables/categories.dart';
import 'tables/counterparties.dart';
import 'tables/fee_rules.dart';
import 'tables/journal_entries.dart';
import 'tables/ledger_accounts.dart';
import 'tables/outbox_mutations.dart';
import 'tables/postings.dart';
import 'tables/transaction_details.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    LedgerAccounts,
    JournalEntries,
    Postings,
    Counterparties,
    Categories,
    TransactionDetails,
    OutboxMutations,
    FeeRules,
    AppSettings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openEncryptedConnection());

  AppDatabase.forTesting(super.executor);

  static LazyDatabase _openEncryptedConnection() {
    return LazyDatabase(() async {
      const secureStorage = FlutterSecureStorage();
      const keyName = 'hisab_bd_database_key_v1';
      final directory = await getApplicationDocumentsDirectory();
      final encryptedFile = File('${directory.path}/hisab_bd_encrypted.sqlite');
      final legacyFile = File('${directory.path}/expense_app.sqlite');

      var key = await secureStorage.read(key: keyName);
      if (key == null) {
        if (await encryptedFile.exists()) {
          throw StateError(
            'Database encryption key is missing. Existing encrypted data was preserved.',
          );
        }
        final random = Random.secure();
        key = List.generate(
          32,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        await secureStorage.write(key: keyName, value: key);
      }
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) {
        throw StateError('Stored database encryption key is invalid.');
      }

      await _migrateLegacyDatabase(
        legacyFile: legacyFile,
        encryptedFile: encryptedFile,
        key: key,
      );

      return NativeDatabase.createInBackground(
        encryptedFile,
        setup: (rawDb) {
          if (rawDb.select('PRAGMA cipher;').isEmpty) {
            throw StateError('Encrypted SQLite build is unavailable.');
          }
          rawDb.execute("PRAGMA key = '$key';");
        },
      );
    });
  }
  static Future<void> _migrateLegacyDatabase({
    required File legacyFile,
    required File encryptedFile,
    required String key,
  }) async {
    if (await encryptedFile.exists()) {
      final encrypted = sqlite.sqlite3.open(encryptedFile.path);
      try {
        encrypted.execute("PRAGMA key = '$key';");
        encrypted.select('SELECT name FROM sqlite_master LIMIT 1;');
      } finally {
        encrypted.close();
      }
      if (await legacyFile.exists()) {
        await legacyFile.delete();
      }
      return;
    }

    if (!await legacyFile.exists()) return;

    final temporaryFile = File('${encryptedFile.path}.migrating');
    if (await temporaryFile.exists()) {
      await temporaryFile.delete();
    }

    final plaintext = sqlite.sqlite3.open(legacyFile.path);
    try {
      plaintext.execute(
        "VACUUM INTO '${_escapeSqlString(temporaryFile.path)}';",
      );
    } finally {
      plaintext.close();
    }

    final encrypted = sqlite.sqlite3.open(temporaryFile.path);
    try {
      encrypted.execute("PRAGMA rekey = '$key';");
    } finally {
      encrypted.close();
    }

    final verification = sqlite.sqlite3.open(temporaryFile.path);
    try {
      verification.execute("PRAGMA key = '$key';");
      verification.select('SELECT name FROM sqlite_master LIMIT 1;');
    } finally {
      verification.close();
    }

    await temporaryFile.rename(encryptedFile.path);
    await legacyFile.delete();
  }

  static String _escapeSqlString(String value) {
    return value.replaceAll("'", "''");
  }

  bool _closed = false;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await super.close();
  }

  @override
  int get schemaVersion => 4;

  Future<void> _installLedgerGuards() async {
    await customStatement('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_journal_reversal_once
      ON journal_entries(reversal_of_id)
      WHERE reversal_of_id IS NOT NULL
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_no_direct_post
      BEFORE INSERT ON journal_entries
      WHEN NEW.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Create a draft journal and validate it before posting');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_validate_post
      BEFORE UPDATE OF status ON journal_entries
      WHEN NEW.status = 'POSTED' AND OLD.status <> 'POSTED'
      BEGIN
        SELECT CASE WHEN
          (SELECT COUNT(*) FROM postings WHERE journal_entry_id = NEW.id) < 2
          THEN RAISE(ABORT, 'A posted journal needs at least two postings') END;
        SELECT CASE WHEN
          (SELECT COUNT(DISTINCT currency_code) FROM postings WHERE journal_entry_id = NEW.id) <> 1
          THEN RAISE(ABORT, 'A journal must use exactly one currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings p
          JOIN ledger_accounts a ON a.id = p.account_id
          WHERE p.journal_entry_id = NEW.id AND p.currency_code <> a.currency_code
        ) THEN RAISE(ABORT, 'Posting currency must match account currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND amount_minor <= 0
        ) THEN RAISE(ABORT, 'Posting amounts must be positive') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND side NOT IN ('DEBIT', 'CREDIT')
        ) THEN RAISE(ABORT, 'Posting side must be DEBIT or CREDIT') END;
        SELECT CASE WHEN
          (SELECT COALESCE(SUM(CASE WHEN side = 'DEBIT' THEN amount_minor ELSE -amount_minor END), 0)
           FROM postings WHERE journal_entry_id = NEW.id) <> 0
          THEN RAISE(ABORT, 'Journal debits and credits must balance') END;
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_update
      BEFORE UPDATE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_delete
      BEFORE DELETE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_insert_into_posted
      BEFORE INSERT ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add postings to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_update_on_posted
      BEFORE UPDATE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      ) OR EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_delete_from_posted
      BEFORE DELETE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_insert_into_posted
      BEFORE INSERT ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add details to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_update_on_posted
      BEFORE UPDATE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_delete_from_posted
      BEFORE DELETE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals cannot be deleted');
      END
    ''');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
      await _installLedgerGuards();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 2) {
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.provider);
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.isActive);
        await migrator.createTable(counterparties);
        await migrator.createTable(categories);
        await migrator.createTable(transactionDetails);
        await migrator.createTable(outboxMutations);
        await migrator.createTable(feeRules);
        await migrator.createTable(appSettings);
      }
      if (from < 4) {
        await _installLedgerGuards();
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}
).hasMatch(key)) {
        throw StateError('Stored database encryption key is invalid.');
      }

      await _migrateLegacyDatabase(
        legacyFile: legacyFile,
        encryptedFile: encryptedFile,
        key: key,
      );

      return NativeDatabase.createInBackground(
        encryptedFile,
        setup: (rawDb) {
          if (rawDb.select('PRAGMA cipher;').isEmpty) {
            throw StateError('Encrypted SQLite build is unavailable.');
          }
          rawDb.execute("PRAGMA key = '$key';");
        },
      );
    });
  }

  static Future<void> _migrateLegacyDatabase({
    required File legacyFile,
    required File encryptedFile,
    required String key,
  }) async {
    if (await encryptedFile.exists()) {
      final encrypted = sqlite.sqlite3.open(encryptedFile.path);
      try {
        encrypted.execute("PRAGMA key = '$key';");
        encrypted.select('SELECT name FROM sqlite_master LIMIT 1;');
      } finally {
        encrypted.close();
      }
      if (await legacyFile.exists()) {
        await legacyFile.delete();
      }
      return;
    }

    if (!await legacyFile.exists()) return;

    final temporaryFile = File('${encryptedFile.path}.migrating');
    if (await temporaryFile.exists()) {
      await temporaryFile.delete();
    }

    final plaintext = sqlite.sqlite3.open(legacyFile.path);
    try {
      plaintext.execute(
        "VACUUM INTO '${_escapeSqlString(temporaryFile.path)}';",
      );
    } finally {
      plaintext.close();
    }

    final encrypted = sqlite.sqlite3.open(temporaryFile.path);
    try {
      encrypted.execute("PRAGMA rekey = '$key';");
    } finally {
      encrypted.close();
    }

    final verification = sqlite.sqlite3.open(temporaryFile.path);
    try {
      verification.execute("PRAGMA key = '$key';");
      verification.select('SELECT name FROM sqlite_master LIMIT 1;');
    } finally {
      verification.close();
    }

    await temporaryFile.rename(encryptedFile.path);
    await legacyFile.delete();
  }

  static String _escapeSqlString(String value) {
    return value.replaceAll("'", "''");
  }

  bool _closed = false;

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await super.close();
  }

  @override
  int get schemaVersion => 4;

  Future<void> _installLedgerGuards() async {
    await customStatement('''
      CREATE UNIQUE INDEX IF NOT EXISTS idx_journal_reversal_once
      ON journal_entries(reversal_of_id)
      WHERE reversal_of_id IS NOT NULL
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_no_direct_post
      BEFORE INSERT ON journal_entries
      WHEN NEW.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Create a draft journal and validate it before posting');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_journal_validate_post
      BEFORE UPDATE OF status ON journal_entries
      WHEN NEW.status = 'POSTED' AND OLD.status <> 'POSTED'
      BEGIN
        SELECT CASE WHEN
          (SELECT COUNT(*) FROM postings WHERE journal_entry_id = NEW.id) < 2
          THEN RAISE(ABORT, 'A posted journal needs at least two postings') END;
        SELECT CASE WHEN
          (SELECT COUNT(DISTINCT currency_code) FROM postings WHERE journal_entry_id = NEW.id) <> 1
          THEN RAISE(ABORT, 'A journal must use exactly one currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings p
          JOIN ledger_accounts a ON a.id = p.account_id
          WHERE p.journal_entry_id = NEW.id AND p.currency_code <> a.currency_code
        ) THEN RAISE(ABORT, 'Posting currency must match account currency') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND amount_minor <= 0
        ) THEN RAISE(ABORT, 'Posting amounts must be positive') END;
        SELECT CASE WHEN EXISTS(
          SELECT 1 FROM postings WHERE journal_entry_id = NEW.id AND side NOT IN ('DEBIT', 'CREDIT')
        ) THEN RAISE(ABORT, 'Posting side must be DEBIT or CREDIT') END;
        SELECT CASE WHEN
          (SELECT COALESCE(SUM(CASE WHEN side = 'DEBIT' THEN amount_minor ELSE -amount_minor END), 0)
           FROM postings WHERE journal_entry_id = NEW.id) <> 0
          THEN RAISE(ABORT, 'Journal debits and credits must balance') END;
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_update
      BEFORE UPDATE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posted_journal_no_delete
      BEFORE DELETE ON journal_entries
      WHEN OLD.status = 'POSTED'
      BEGIN
        SELECT RAISE(ABORT, 'Posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_insert_into_posted
      BEFORE INSERT ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add postings to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_update_on_posted
      BEFORE UPDATE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      ) OR EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_posting_no_delete_from_posted
      BEFORE DELETE ON postings
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Postings in posted journals cannot be deleted');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_insert_into_posted
      BEFORE INSERT ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = NEW.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Cannot add details to a posted journal');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_update_on_posted
      BEFORE UPDATE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals are immutable');
      END
    ''');

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS trg_details_no_delete_from_posted
      BEFORE DELETE ON transaction_details
      WHEN EXISTS(
        SELECT 1 FROM journal_entries WHERE id = OLD.journal_entry_id AND status = 'POSTED'
      )
      BEGIN
        SELECT RAISE(ABORT, 'Details of posted journals cannot be deleted');
      END
    ''');
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
      await _installLedgerGuards();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      if (from < 2) {
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.provider);
        await migrator.addColumn(ledgerAccounts, ledgerAccounts.isActive);
        await migrator.createTable(counterparties);
        await migrator.createTable(categories);
        await migrator.createTable(transactionDetails);
        await migrator.createTable(outboxMutations);
        await migrator.createTable(feeRules);
        await migrator.createTable(appSettings);
      }
      if (from < 4) {
        await _installLedgerGuards();
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
    },
  );
}
