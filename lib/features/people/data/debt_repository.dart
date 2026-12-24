import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/ledger/ledger_validator.dart';

class DebtRepository {
  DebtRepository(this.db);

  final AppDatabase db;

  Future<void> initialize() async {
    final existing = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.equals('wallet-cash')))
        .getSingleOrNull();
    if (existing == null) {
      await db.into(db.ledgerAccounts).insert(
        LedgerAccountsCompanion.insert(
          id: 'wallet-cash',
          name: 'নগদ টাকা',
          accountType: 'ASSET',
          normalSide: 'DEBIT',
          createdAtUtcEpochMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    }
  }

  Future<List<Counterparty>> getPeople() {
    return (db.select(db.counterparties)
          ..orderBy([(person) => OrderingTerm.asc(person.displayName)]))
        .get();
  }

  Stream<List<Counterparty>> watchPeople() {
    return (db.select(db.counterparties)
          ..orderBy([(person) => OrderingTerm.asc(person.displayName)]))
        .watch();
  }

  Future<void> addPerson({
    required String id,
    required String name,
    String? phone,
    String? relationTag,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty || cleanName.length > 120) {
      throw ArgumentError('নাম ১ থেকে ১২০ অক্ষরের মধ্যে হতে হবে।');
    }
    await db.into(db.counterparties).insert(
      CounterpartiesCompanion.insert(
        id: id,
        displayName: cleanName,
        phone: Value(phone?.trim().isEmpty == true ? null : phone?.trim()),
        relationTag: Value(
          relationTag?.trim().isEmpty == true ? null : relationTag?.trim(),
        ),
        createdAtUtcEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<int> getReceivableBalanceMinor(String personId) {
    return _accountBalanceMinor('receivable-$personId', 'DEBIT');
  }

  Future<int> getPayableBalanceMinor(String personId) async {
    return _accountBalanceMinor('payable-$personId', 'CREDIT');
  }

  Future<void> recordMoneyGiven({
    required String personId,
    required int amountMinor,
    String? note,
  }) async {
    await _validatePersonAndAmount(personId, amountMinor);
    await _ensureCashWallet();
    final cashBalance = await _accountBalanceMinor('wallet-cash', 'DEBIT');
    if (cashBalance < amountMinor) {
      throw ArgumentError('নগদ ওয়ালেটে পর্যাপ্ত ব্যালেন্স নেই।');
    }
    final person = await _getPerson(personId);
    final accountId = 'receivable-$personId';
    await _ensurePersonAccount(
      id: accountId,
      name: 'পাওনা: ${person.displayName}',
      accountType: 'ASSET',
      normalSide: 'DEBIT',
    );
    await _postJournal(
      entryType: 'MONEY_GIVEN',
      transactionType: 'MONEY_GIVEN',
      debitAccountId: accountId,
      creditAccountId: 'wallet-cash',
      personId: personId,
      amountMinor: amountMinor,
      note: note,
    );
  }

  Future<void> recordMoneyReceived({
    required String personId,
    required int amountMinor,
    String? note,
  }) async {
    await _validatePersonAndAmount(personId, amountMinor);
    await _ensureCashWallet();
    final person = await _getPerson(personId);
    final accountId = 'payable-$personId';
    await _ensurePersonAccount(
      id: accountId,
      name: 'দেনা: ${person.displayName}',
      accountType: 'LIABILITY',
      normalSide: 'CREDIT',
    );
    await _postJournal(
      entryType: 'MONEY_RECEIVED',
      transactionType: 'MONEY_RECEIVED',
      debitAccountId: 'wallet-cash',
      creditAccountId: accountId,
      personId: personId,
      amountMinor: amountMinor,
      note: note,
    );
  }

  Future<void> receiveRepayment({
    required String personId,
    required int amountMinor,
    String? note,
  }) async {
    await _validatePersonAndAmount(personId, amountMinor);
    final outstanding = await getReceivableBalanceMinor(personId);
    if (amountMinor > outstanding) {
      throw ArgumentError('পাওনার চেয়ে বেশি টাকা গ্রহণ করা যাবে না।');
    }
    await _postJournal(
      entryType: 'REPAYMENT_RECEIVED',
      transactionType: 'REPAYMENT_RECEIVED',
      debitAccountId: 'wallet-cash',
      creditAccountId: 'receivable-$personId',
      personId: personId,
      amountMinor: amountMinor,
      note: note,
    );
  }

  Future<void> payRepayment({
    required String personId,
    required int amountMinor,
    String? note,
  }) async {
    await _validatePersonAndAmount(personId, amountMinor);
    final outstanding = await getPayableBalanceMinor(personId);
    if (amountMinor > outstanding) {
      throw ArgumentError('দেনার চেয়ে বেশি টাকা পরিশোধ করা যাবে না।');
    }
    await _ensureCashWallet();
    final cashBalance = await _accountBalanceMinor('wallet-cash', 'DEBIT');
    if (cashBalance < amountMinor) {
      throw ArgumentError('নগদ ওয়ালেটে পর্যাপ্ত ব্যালেন্স নেই।');
    }
    await _postJournal(
      entryType: 'REPAYMENT_PAID',
      transactionType: 'REPAYMENT_PAID',
      debitAccountId: 'payable-$personId',
      creditAccountId: 'wallet-cash',
      personId: personId,
      amountMinor: amountMinor,
      note: note,
    );
  }

  Future<void> _validatePersonAndAmount(String personId, int amountMinor) async {
    if (amountMinor <= 0) {
      throw ArgumentError('টাকার পরিমাণ শূন্যের বেশি হতে হবে।');
    }
    await _getPerson(personId);
  }

  Future<Counterparty> _getPerson(String personId) {
    return (db.select(db.counterparties)
          ..where((person) => person.id.equals(personId)))
        .getSingle();
  }

  Future<void> _ensureCashWallet() async {
    final cash = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.equals('wallet-cash')))
        .getSingleOrNull();
    if (cash == null) {
      await initialize();
    }
  }

  Future<void> _ensurePersonAccount({
    required String id,
    required String name,
    required String accountType,
    required String normalSide,
  }) async {
    final existing = await (db.select(db.ledgerAccounts)
          ..where((account) => account.id.equals(id)))
        .getSingleOrNull();
    if (existing != null) return;
    await db.into(db.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: id,
        name: name,
        accountType: accountType,
        normalSide: normalSide,
        createdAtUtcEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<int> _accountBalanceMinor(String accountId, String normalSide) async {
    final rows = await db.customSelect(
      'SELECT COALESCE(SUM(CASE WHEN p.side = ? THEN p.amount_minor ELSE -p.amount_minor END), 0) AS balance '
      'FROM postings p INNER JOIN journal_entries j ON j.id = p.journal_entry_id '
      'WHERE p.account_id = ? AND j.status = \'POSTED\'',
      variables: [Variable<String>(normalSide), Variable<String>(accountId)],
      readsFrom: {db.postings, db.journalEntries},
    ).get();
    return rows.first.read<int>('balance');
  }

  Future<void> _postJournal({
    required String entryType,
    required String transactionType,
    required String debitAccountId,
    required String creditAccountId,
    required String personId,
    required int amountMinor,
    String? note,
  }) async {
    const validator = LedgerValidator();
    validator.validate([
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: 'BDT',
        side: PostingSide.debit,
      ),
      PostingDraft(
        amountMinor: amountMinor,
        currencyCode: 'BDT',
        side: PostingSide.credit,
      ),
    ]);

    final now = DateTime.now();
    final id = 'journal-debt-${now.microsecondsSinceEpoch}';
    final cleanNote = note?.trim();
    await db.transaction(() async {
      await db.into(db.journalEntries).insert(
        JournalEntriesCompanion.insert(
          id: id,
          idempotencyKey: id,
          entryType: entryType,
          occurredAtUtcEpochMs: now.millisecondsSinceEpoch,
          effectiveDateIso: now.toIso8601String().substring(0, 10),
          timezoneId: 'Asia/Dhaka',
          createdAtUtcEpochMs: now.millisecondsSinceEpoch,
          description: Value(cleanNote?.isEmpty == true ? null : cleanNote),
          status: const Value('DRAFT'),
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-debit',
          journalEntryId: id,
          accountId: debitAccountId,
          side: 'DEBIT',
          amountMinor: amountMinor,
          currencyCode: 'BDT',
        ),
      );
      await db.into(db.postings).insert(
        PostingsCompanion.insert(
          id: '${id}-credit',
          journalEntryId: id,
          accountId: creditAccountId,
          side: 'CREDIT',
          amountMinor: amountMinor,
          currencyCode: 'BDT',
        ),
      );
      await db.into(db.transactionDetails).insert(
        TransactionDetailsCompanion.insert(
          journalEntryId: id,
          transactionType: transactionType,
          counterpartyId: Value(personId),
          note: Value(cleanNote?.isEmpty == true ? null : cleanNote),
        ),
      );
      await (db.update(db.journalEntries)..where((entry) => entry.id.equals(id)))
          .write(const JournalEntriesCompanion(status: Value('POSTED')));
    });
  }
}
