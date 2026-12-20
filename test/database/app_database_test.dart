import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await database.close();
  });

  test('creates all nine MVP database tables', () async {
    expect(
      await database.select(database.ledgerAccounts).get(),
      isEmpty,
    );
    expect(
      await database.select(database.journalEntries).get(),
      isEmpty,
    );
    expect(await database.select(database.postings).get(), isEmpty);
    expect(
      await database.select(database.counterparties).get(),
      isEmpty,
    );
    expect(await database.select(database.categories).get(), isEmpty);
    expect(
      await database.select(database.transactionDetails).get(),
      isEmpty,
    );
    expect(
      await database.select(database.outboxMutations).get(),
      isEmpty,
    );
    expect(await database.select(database.feeRules).get(), isEmpty);
    expect(await database.select(database.appSettings).get(), isEmpty);
  });

  test('ledger account defaults to active BDT account', () async {
    await database.into(database.ledgerAccounts).insert(
      LedgerAccountsCompanion.insert(
        id: 'cash',
        name: 'Cash',
        accountType: 'ASSET',
        normalSide: 'DEBIT',
        createdAtUtcEpochMs: 1,
      ),
    );

    final account = await database.select(database.ledgerAccounts).getSingle();
    expect(account.currencyCode, 'BDT');
    expect(account.isActive, isTrue);
    expect(account.provider, isNull);
  });
}
