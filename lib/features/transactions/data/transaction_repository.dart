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
      "MAX(p.amount_minor) AS amount_minor "
      "FROM journal_entries j INNER JOIN postings p ON p.journal_entry_id = j.id "
      "WHERE j.status = 'POSTED' AND p.account_id = 'wallet-cash' "
      "GROUP BY j.id ORDER BY j.occurred_at_utc_epoch_ms DESC LIMIT 20",
      readsFrom: {db.journalEntries, db.postings},
    ).watch();
  }

  Future<void> addTransaction({
    required int amountMinor,
    required bool isExpense,
    required String description,
    required String categoryId,
  }) async {
    if (amountMinor <= 0) {
      throw ArgumentError('টাকার পরিমাণ শূন্যের বেশি হতে হবে।');
    }
    final category = await (db.select(db.categories)
      ..where((t) => t.id.equals(categoryId))).getSingle();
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
        currencyCode: 'BDT',
        side: isExpense ? PostingSide.credit : PostingSide.debit,
      ),
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: 'BDT',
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
        accountId: 'wallet-cash',
        side: isExpense ? 'CREDIT' : 'DEBIT',
        amountMinor: amountMinor,
        currencyCode: 'BDT',
      );
      final categoryPosting = PostingsCompanion.insert(
        id: '${id}-category',
        journalEntryId: id,
        accountId: accountId,
        side: isExpense ? 'DEBIT' : 'CREDIT',
        amountMinor: amountMinor,
        currencyCode: 'BDT',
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
}
