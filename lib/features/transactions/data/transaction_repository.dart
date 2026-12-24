import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/ledger/ledger_validator.dart';

class TransactionRepository {
  TransactionRepository(this.db);

  final AppDatabase db;

  Future<void> initialize() async {
    final now = DateTime.now().millisecondsSinceEpoch;


    await db.transaction(() async {
      await _ensureAccount(
        id: 'wallet-cash',
        name: 'নগদ টাকা',
        type: 'ASSET',
        normalSide: 'DEBIT',
        now: now,
      );
      await _ensureCategory(
        id: 'category-food',
        bn: 'খাবার',
        en: 'Food',
        type: 'EXPENSE',
        accountId: 'account-expense-food',
        accountName: 'খাবার খরচ',
        now: now,
      );
      await _ensureCategory(
        id: 'category-transport',
        bn: 'যাতায়াত',
        en: 'Transport',
        type: 'EXPENSE',
        accountId: 'account-expense-transport',
        accountName: 'যাতায়াত খরচ',
        now: now,
      );
      await _ensureCategory(
        id: 'category-other',
        bn: 'অন্যান্য',
        en: 'Other',
        type: 'EXPENSE',
        accountId: 'account-expense-other',
        accountName: 'অন্যান্য খরচ',
        now: now,
      );
      await _ensureCategory(
        id: 'category-income',
        bn: 'অন্যান্য আয়',
        en: 'Other income',
        type: 'INCOME',
        accountId: 'account-income-other',
        accountName: 'অন্যান্য আয়',
        now: now,
      );
    });
  }

  Future<void> _ensureAccount({
    required String id,
    required String name,
    required String type,
    required String normalSide,
    required int now,
  }) async {
    final existing = await (db.select(db.ledgerAccounts)
      ..where((t) => t.id.equals(id))).getSingleOrNull();
    if (existing != null) return;
    await db.into(db.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: id,
        name: name,
        accountType: type,
        normalSide: normalSide,
        createdAtUtcEpochMs: now,
      ),
    );
  }

  Future<void> _ensureCategory({
    required String id,
    required String bn,
    required String en,
    required String type,
    required String accountId,
    required String accountName,
    required int now,
  }) async {
    final existing = await (db.select(db.categories)
      ..where((t) => t.id.equals(id))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.categories).insert(
        CategoriesCompanion.insert(
          id: id,
          nameBn: bn,
          nameEn: en,
          categoryType: type,
          isDefault: const Value(true),
        ),
      );
    }
    await _ensureAccount(
      id: accountId,
      name: accountName,
      type: type == 'EXPENSE' ? 'EXPENSE' : 'INCOME',
      normalSide: type == 'EXPENSE' ? 'DEBIT' : 'CREDIT',
      now: now,
    );
  }

  Future<int> getCashBalanceMinor() async {
    final rows = await db.customSelect(
      "SELECT COALESCE(SUM(CASE WHEN p.side = 'DEBIT' THEN p.amount_minor ELSE -p.amount_minor END), 0) AS balance "
      "FROM postings p INNER JOIN journal_entries j ON j.id = p.journal_entry_id "
      "WHERE p.account_id = 'wallet-cash' AND j.status = 'POSTED'",
      readsFrom: {db.postings, db.journalEntries},
    ).get();
    return rows.first.read<int>('balance');
  }

  Stream<List<QueryRow>> watchRecentTransactions() {
    return db.customSelect(
      "SELECT j.id, j.entry_type, j.description, j.effective_date_iso, "
      "MAX(p.amount_minor) AS amount_minor, "
      "SUM(CASE WHEN p.side = 'DEBIT' THEN p.amount_minor ELSE -p.amount_minor END) AS cash_effect_minor "
      "FROM journal_entries j INNER JOIN postings p ON p.journal_entry_id = j.id "
      "INNER JOIN ledger_accounts a ON a.id = p.account_id "
      "WHERE j.status = 'POSTED' AND a.account_type = 'ASSET' AND a.id LIKE 'wallet-%' AND a.id LIKE 'wallet-%' "
      "GROUP BY j.id ORDER BY j.occurred_at_utc_epoch_ms DESC LIMIT 20",
      readsFrom: {db.journalEntries, db.postings, db.ledgerAccounts},
    ).watch();
  }

  Future<void> addTransaction({
    required int amountMinor,
    required bool isExpense,
    required String description,
    required String categoryId,
    String walletId = 'wallet-cash',
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('টাকার পরিমাণ শূন্যের বেশি হতে হবে।');
    }
    final category = await (db.select(db.categories)
      ..where((t) => t.id.equals(categoryId))).getSingle();
    final wallet = await (db.select(db.ledgerAccounts)
      ..where((account) => account.id.equals(walletId))).getSingleOrNull();
    if (wallet == null || !wallet.id.startsWith('wallet-') || wallet.accountType != 'ASSET' || !wallet.isActive) {
      throw ArgumentError('একটি সক্রিয় ওয়ালেট নির্বাচন করুন।');
    }
    if (wallet.currencyCode != 'BDT') {
      throw ArgumentError('আয়-ব্যয়ের ক্যাটাগরি বর্তমানে শুধু BDT ওয়ালেটে সমর্থিত।');
    }
    final accountId = switch (categoryId) {
      'category-food' => 'account-expense-food',
      'category-transport' => 'account-expense-transport',
      'category-other' => 'account-expense-other',
      _ => 'account-income-other',
    };
    final now = DateTime.now();
    final id = 'journal-${now.microsecondsSinceEpoch}';
    final epoch = now.millisecondsSinceEpoch;
    final isActuallyExpense = category.categoryType == 'EXPENSE';
    if (category.categoryType != 'EXPENSE' && category.categoryType != 'INCOME') {
      throw ArgumentError('এই ক্যাটাগরির ধরন সমর্থিত নয়।');
    }
    if (isActuallyExpense != isExpense) {
      throw ArgumentError('লেনদেনের ধরন ও ক্যাটাগরি মিলছে না।');
    }

    const validator = LedgerValidator();
    validator.validate([
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
        side: isExpense ? PostingSide.credit : PostingSide.debit,
      ),
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
        side: isExpense ? PostingSide.debit : PostingSide.credit,
      ),
    ]);

    await db.transaction(() async {
      await db.into(db.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: id,
          idempotencyKey: id,
          entryType: isExpense ? 'EXPENSE' : 'INCOME',
          occurredAtUtcEpochMs: epoch,
          effectiveDateIso: now.toIso8601String().substring(0, 10),
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: epoch,
          description: Value(description.trim().isEmpty ? null : description.trim()),
          status: const Value('DRAFT'),
        ),
      );
      final walletPosting = PostingsCompanion.insert(
        id: '${id}-wallet',
        journalEntryId: id,
        accountId: walletId,
        side: isExpense ? 'CREDIT' : 'DEBIT',
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
      );
      final categoryPosting = PostingsCompanion.insert(
        id: '${id}-category',
        journalEntryId: id,
        accountId: accountId,
        side: isExpense ? 'DEBIT' : 'CREDIT',
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
      );
      await db.into(db.postings).insert(walletPosting);
      await db.into(db.postings).insert(categoryPosting);
      await db.into(db.transactionDetails).insert(
        TransactionDetailsCompanion.insert(
          journalEntryId: id,
          transactionType: isExpense ? 'EXPENSE' : 'INCOME',
          categoryId: Value(categoryId),
          note: Value(description.trim().isEmpty ? null : description.trim()),
        ),
      );
      await (db.update(db.journalEntries)..where((t) => t.id.equals(id)))
          .write(const JournalEntriesCompanion(status: Value('POSTED')));
    });
  }

  Stream<List<QueryRow>> watchAllTransactions({
    String? type,
    String? search,
  }) {
    final filters = <String>[];
    final variables = <Variable>[];
    if (type != null) {
      filters.add('j.entry_type = ?');
      variables.add(Variable<String>(type));
    }
    if (search != null && search.trim().isNotEmpty) {
      filters.add("COALESCE(j.description, td.note, '') LIKE '%' || ? || '%'");
      variables.add(Variable<String>(search.trim()));
    }
    final filterSql = filters.isEmpty ? '' : 'AND ${filters.join(' AND ')} ';
    return db.customSelect(
      "SELECT j.id, j.entry_type, j.description, j.effective_date_iso, "
      "j.reversal_of_id, MAX(p.amount_minor) AS amount_minor, "
      "SUM(CASE WHEN p.side = 'DEBIT' THEN p.amount_minor ELSE -p.amount_minor END) AS cash_effect_minor, "
      "COALESCE(c.name_bn, '') AS category_name, COALESCE(cp.display_name, '') AS person_name, "
      "EXISTS(SELECT 1 FROM journal_entries r WHERE r.reversal_of_id = j.id) AS has_reversal "
      "FROM journal_entries j "
      "INNER JOIN postings p ON p.journal_entry_id = j.id "
      "INNER JOIN ledger_accounts a ON a.id = p.account_id "
      "LEFT JOIN transaction_details td ON td.journal_entry_id = j.id "
      "LEFT JOIN categories c ON c.id = td.category_id "
      "LEFT JOIN counterparties cp ON cp.id = td.counterparty_id "
      "WHERE j.status = 'POSTED' AND a.account_type = 'ASSET' AND a.id LIKE 'wallet-%' "
      "$filterSql"
      "GROUP BY j.id ORDER BY j.occurred_at_utc_epoch_ms DESC",
      variables: variables,
      readsFrom: {db.journalEntries, db.postings, db.ledgerAccounts, db.transactionDetails, db.categories, db.counterparties},
    ).watch();
  }

  Future<void> reverseTransaction(String journalId) async {
    final original = await (db.select(db.journalEntries)
          ..where((entry) => entry.id.equals(journalId)))
        .getSingleOrNull();
    if (original == null || original.status != 'POSTED') {
      throw ArgumentError('শুধু সংরক্ষিত লেনদেন বাতিল করা যাবে।');
    }
    if (original.reversalOfId != null) {
      throw ArgumentError('একটি reversal আবার reversal করা যাবে না।');
    }
    final existingReversal = await (db.select(db.journalEntries)
          ..where((entry) => entry.reversalOfId.equals(journalId)))
        .getSingleOrNull();
    if (existingReversal != null) {
      throw ArgumentError('এই লেনদেনটি ইতিমধ্যে বাতিল করা হয়েছে।');
    }

    final originalPostings = await (db.select(db.postings)
          ..where((posting) => posting.journalEntryId.equals(journalId)))
        .get();
    if (originalPostings.length < 2) {
      throw StateError('মূল লেনদেনের হিসাব অসম্পূর্ণ।');
    }
    const validator = LedgerValidator();
    validator.validate(originalPostings.map((posting) => PostingDraft(
      amountMinor: posting.amountMinor,
      currencyCode: posting.currencyCode,
      side: posting.side == 'DEBIT' ? PostingSide.credit : PostingSide.debit,
    )).toList());

    final now = DateTime.now();
    final reversalId = 'journal-reversal-${now.microsecondsSinceEpoch}';
    await db.transaction(() async {
      await db.into(db.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: reversalId,
          idempotencyKey: reversalId,
          entryType: 'REVERSAL',
          occurredAtUtcEpochMs: now.millisecondsSinceEpoch,
          effectiveDateIso: now.toIso8601String().substring(0, 10),
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: now.millisecondsSinceEpoch,
          description: Value('বাতিল: ${original.description ?? original.entryType}'),
          reversalOfId: Value(journalId),
          status: const Value('DRAFT'),
        ),
      );
      for (final posting in originalPostings) {
        await db.into(db.postings).insert(
          PostingsCompanion.insert(
            id: '${reversalId}-${posting.id}',
            journalEntryId: reversalId,
            accountId: posting.accountId,
            side: posting.side == 'DEBIT' ? 'CREDIT' : 'DEBIT',
            amountMinor: posting.amountMinor,
            currencyCode: posting.currencyCode,
          ),
        );
      }
      await db.into(db.transactionDetails).insert(
        TransactionDetailsCompanion.insert(
          journalEntryId: reversalId,
          transactionType: 'REVERSAL',
          note: Value('মূল লেনদেন: $journalId'),
        ),
      );
      await (db.update(db.journalEntries)
            ..where((entry) => entry.id.equals(reversalId)))
          .write(const JournalEntriesCompanion(status: Value('POSTED')));
    });
  }

  Future<List<LedgerAccount>> getWallets() {
    return (db.select(db.ledgerAccounts)
          ..where((account) =>
              account.accountType.equals('ASSET') &
              account.id.like('wallet-%') &
              account.isActive.equals(true))
          ..orderBy([(account) => OrderingTerm.asc(account.createdAtUtcEpochMs)]))
        .get();
  }

  Stream<List<LedgerAccount>> watchWallets() {
    return (db.select(db.ledgerAccounts)
          ..where((account) =>
              account.accountType.equals('ASSET') &
              account.id.like('wallet-%') &
              account.isActive.equals(true))
          ..orderBy([(account) => OrderingTerm.asc(account.createdAtUtcEpochMs)]))
        .watch();
  }

  Future<int> getWalletBalanceMinor(String walletId) async {
    final rows = await db.customSelect(
      "SELECT COALESCE(SUM(CASE WHEN p.side = 'DEBIT' THEN p.amount_minor ELSE -p.amount_minor END), 0) AS balance "
      "FROM postings p INNER JOIN journal_entries j ON j.id = p.journal_entry_id "
      "WHERE p.account_id = ? AND j.status = 'POSTED'",
      variables: [Variable<String>(walletId)],
      readsFrom: {db.postings, db.journalEntries},
    ).get();
    return rows.first.read<int>('balance');
  }

  Future<void> createWallet({
    required String id,
    required String name,
    String? provider,
    String currencyCode = 'BDT',
  }) async {
    final cleanName = name.trim();
    if (!id.startsWith('wallet-')) {
      throw ArgumentError('Wallet ID must use the wallet- prefix.');
    }
    if (cleanName.isEmpty || cleanName.length > 100) {
      throw ArgumentError('ওয়ালেটের নাম ১ থেকে ১০০ অক্ষরের মধ্যে হতে হবে।');
    }
    if (!RegExp(r'^[A-Z]{3}$').hasMatch(currencyCode)) {
      throw ArgumentError('সঠিক ISO currency code দিন।');
    }
    final existing = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.equals(id)))
        .getSingleOrNull();
    if (existing != null) throw ArgumentError('এই ওয়ালেটটি আগে থেকেই আছে।');

    await db.into(db.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: id,
        name: cleanName,
        accountType: 'ASSET',
        normalSide: 'DEBIT',
        currencyCode: Value(currencyCode),
        provider: Value(provider?.trim().isEmpty == true ? null : provider?.trim()),
        createdAtUtcEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> setOpeningBalance({
    required String walletId,
    required int amountMinor,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('প্রারম্ভিক ব্যালেন্স শূন্যের বেশি হতে হবে।');
    }
    final wallet = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.equals(walletId)))
        .getSingleOrNull();
    if (wallet == null || !wallet.id.startsWith('wallet-') || wallet.accountType != 'ASSET' || !wallet.isActive) {
      throw ArgumentError('একটি সক্রিয় ওয়ালেট নির্বাচন করুন।');
    }
    if (wallet.currencyCode != 'BDT') {
      throw ArgumentError('প্রারম্ভিক ব্যালেন্স বর্তমানে শুধু BDT-তে সমর্থিত।');
    }
    final existingPosting = await (db.select(db.postings)
          ..where((posting) => posting.accountId.equals(walletId)))
        .getSingleOrNull();
    if (existingPosting != null) {
      throw ArgumentError('এই ওয়ালেটে আগে থেকেই লেনদেন আছে।');
    }

    await _ensureAccount(
      id: 'equity-opening-balance',
      name: 'প্রারম্ভিক ব্যালেন্স',
      type: 'EQUITY',
      normalSide: 'CREDIT',
      now: DateTime.now().millisecondsSinceEpoch,
    );
    const validator = LedgerValidator();
    validator.validate([
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
        side: PostingSide.debit,
      ),
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: wallet.currencyCode,
        side: PostingSide.credit,
      ),
    ]);

    final now = DateTime.now();
    final id = 'journal-opening-${now.microsecondsSinceEpoch}';
    await db.transaction(() async {
      await db.into(db.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: id,
          idempotencyKey: 'opening-balance-$walletId',
          entryType: 'OPENING_BALANCE',
          occurredAtUtcEpochMs: now.millisecondsSinceEpoch,
          effectiveDateIso: now.toIso8601String().substring(0, 10),
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: now.millisecondsSinceEpoch,
          description: Value('প্রারম্ভিক ব্যালেন্স'),
          status: const Value('DRAFT'),
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-wallet',
          journalEntryId: id,
          accountId: walletId,
          side: 'DEBIT',
          amountMinor: amountMinor,
          currencyCode: wallet.currencyCode,
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-equity',
          journalEntryId: id,
          accountId: 'equity-opening-balance',
          side: 'CREDIT',
          amountMinor: amountMinor,
          currencyCode: wallet.currencyCode,
        ),
      );
      await db.into(db.transactionDetails).insert(
        TransactionDetailsCompanion.insert(
          journalEntryId: id,
          transactionType: 'OPENING_BALANCE',
        ),
      );
      await (db.update(db.journalEntries)..where((entry) => entry.id.equals(id)))
          .write(const JournalEntriesCompanion(status: Value('POSTED')));
    });
  }

  Future<void> transfer({
    required String fromWalletId,
    required String toWalletId,
    required int amountMinor,
    required String description,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('টাকার পরিমাণ শূন্যের বেশি হতে হবে।');
    }
    if (fromWalletId == toWalletId) {
      throw ArgumentError('একই ওয়ালেটে টাকা স্থানান্তর করা যাবে না।');
    }
    final accounts = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.isIn([fromWalletId, toWalletId])))
        .get();
    if (accounts.length != 2 ||
        accounts.any((account) =>
            !account.id.startsWith('wallet-') || account.accountType != 'ASSET' || !account.isActive)) {
      throw ArgumentError('সক্রিয় দুটি ওয়ালেট নির্বাচন করুন।');
    }
    if (accounts[0].currencyCode != accounts[1].currencyCode) {
      throw ArgumentError('ভিন্ন মুদ্রার ওয়ালেটের মধ্যে সরাসরি স্থানান্তর করা যাবে না।');
    }
    final availableBalance = await getWalletBalanceMinor(fromWalletId);
    if (availableBalance < amountMinor) {
      throw ArgumentError('উৎস ওয়ালেটে পর্যাপ্ত ব্যালেন্স নেই।');
    }

    const validator = LedgerValidator();
    validator.validate([
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: accounts[0].currencyCode,
        side: PostingSide.credit,
      ),
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: accounts[0].currencyCode,
        side: PostingSide.debit,
      ),
    ]);

    final now = DateTime.now();
    final id = 'journal-transfer-${now.microsecondsSinceEpoch}';
    final note = description.trim();
    await db.transaction(() async {
      await db.into(db.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: id,
          idempotencyKey: id,
          entryType: 'TRANSFER',
          occurredAtUtcEpochMs: now.millisecondsSinceEpoch,
          effectiveDateIso: now.toIso8601String().substring(0, 10),
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: now.millisecondsSinceEpoch,
          description: Value(note.isEmpty ? null : note),
          status: const Value('DRAFT'),
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-from',
          journalEntryId: id,
          accountId: fromWalletId,
          side: 'CREDIT',
          amountMinor: amountMinor,
          currencyCode: accounts[0].currencyCode,
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-to',
          journalEntryId: id,
          accountId: toWalletId,
          side: 'DEBIT',
          amountMinor: amountMinor,
          currencyCode: accounts[0].currencyCode,
        ),
      );
      await db.into(db.transactionDetails).insert(
        TransactionDetailsCompanion.insert(
          journalEntryId: id,
          transactionType: 'TRANSFER',
          note: Value(note.isEmpty ? null : note),
        ),
      );
      await (db.update(db.journalEntries)..where((entry) => entry.id.equals(id)))
          .write(const JournalEntriesCompanion(status: Value('POSTED')));
    });
  }

}
