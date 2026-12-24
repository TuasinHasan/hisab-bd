import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:expense_app/features/people/data/debt_repository.dart';
import 'package:expense_app/features/transactions/data/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late DebtRepository debts;
  late TransactionRepository transactions;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    debts = DebtRepository(database);
    transactions = TransactionRepository(database);
    await transactions.initialize();
    await debts.initialize();
  });

  tearDown(() async {
    await database.close();
  });

  test('tracks money given and partial repayment received', () async {
    await transactions.addTransaction(
      amountMinor: 10000,
      isExpense: false,
      description: 'আয়',
      categoryId: 'category-income',
    );
    await debts.addPerson(id: 'person-1', name: 'রহিম');

    await debts.recordMoneyGiven(personId: 'person-1', amountMinor: 5000);
    expect(await debts.getReceivableBalanceMinor('person-1'), 5000);
    expect(await transactions.getWallets(), hasLength(1));

    await debts.receiveRepayment(personId: 'person-1', amountMinor: 2000);
    expect(await debts.getReceivableBalanceMinor('person-1'), 3000);
    expect(await transactions.getCashBalanceMinor(), 7000);
  });

  test('tracks money received and partial repayment paid', () async {
    await debts.addPerson(id: 'person-2', name: 'করিম');

    await debts.recordMoneyReceived(personId: 'person-2', amountMinor: 6000);
    expect(await debts.getPayableBalanceMinor('person-2'), 6000);

    await debts.payRepayment(personId: 'person-2', amountMinor: 2500);
    expect(await debts.getPayableBalanceMinor('person-2'), 3500);
    expect(await transactions.getCashBalanceMinor(), 3500);
  });

  test('rejects repayments larger than the outstanding amount', () async {
    await debts.addPerson(id: 'person-3', name: 'জামাল');
    await debts.recordMoneyReceived(personId: 'person-3', amountMinor: 1000);

    await expectLater(
      debts.payRepayment(personId: 'person-3', amountMinor: 1001),
      throwsArgumentError,
    );
    expect(await debts.getPayableBalanceMinor('person-3'), 1000);
  });
}
