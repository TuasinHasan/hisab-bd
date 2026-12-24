import 'package:drift/native.dart';
import 'package:expense_app/core/database/app_database.dart';
import 'package:expense_app/features/reports/data/report_repository.dart';
import 'package:expense_app/features/transactions/data/transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late TransactionRepository transactions;
  late ReportRepository reports;

  setUp(() async {
    database = AppDatabase.forTesting(NativeDatabase.memory());
    transactions = TransactionRepository(database);
    reports = ReportRepository(database);
    await transactions.initialize();
  });

  tearDown(() async {
    await database.close();
  });

  test('monthly report totals income and expenses without counting transfers', () async {
    final now = DateTime.now();
    await transactions.createWallet(
      id: 'wallet-bank-report',
      name: 'ব্যাংক',
      provider: 'BANK',
    );
    await transactions.addTransaction(
      amountMinor: 10000,
      isExpense: false,
      description: 'বেতন',
      categoryId: 'category-income',
    );
    await transactions.addTransaction(
      amountMinor: 2500,
      isExpense: true,
      description: 'খাবার',
      categoryId: 'category-food',
    );
    await transactions.addTransaction(
      amountMinor: 5000,
      isExpense: false,
      description: 'অন্য ব্যাংক আয়',
      categoryId: 'category-income',
      walletId: 'wallet-bank-report',
    );

    final report = await reports.getMonthlyReport(now);

    expect(report.incomeMinor, 15000);
    expect(report.expenseMinor, 2500);
    expect(report.netMinor, 12500);
    expect(report.categories, hasLength(2));
  });
}
