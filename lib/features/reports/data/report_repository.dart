import 'dart:convert';
import 'dart:io';

import 'package:cross_file/cross_file.dart';
import 'package:drift/drift.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/database/app_database.dart';

class CategoryReport {
  const CategoryReport({
    required this.name,
    required this.type,
    required this.amountMinor,
  });

  final String name;
  final String type;
  final int amountMinor;
}

class MonthlyReport {
  const MonthlyReport({
    required this.year,
    required this.month,
    required this.incomeMinor,
    required this.expenseMinor,
    required this.categories,
  });

  final int year;
  final int month;
  final int incomeMinor;
  final int expenseMinor;
  final List<CategoryReport> categories;

  int get netMinor => incomeMinor - expenseMinor;
}

class ReportRepository {
  ReportRepository(this.db);

  final AppDatabase db;

  Future<MonthlyReport> getMonthlyReport(DateTime month) async {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final rows = await db.customSelect(
      "SELECT td.transaction_type AS transaction_type, "
      "COALESCE(c.name_bn, 'অন্যান্য') AS category_name, "
      "SUM(p.amount_minor) AS total_minor "
      "FROM journal_entries j "
      "INNER JOIN transaction_details td ON td.journal_entry_id = j.id "
      "INNER JOIN postings p ON p.journal_entry_id = j.id "
      "INNER JOIN ledger_accounts a ON a.id = p.account_id "
      "LEFT JOIN categories c ON c.id = td.category_id "
      "WHERE j.status = 'POSTED' AND j.effective_date_iso >= ? "
      "AND j.effective_date_iso < ? "
      "AND td.transaction_type IN ('INCOME', 'EXPENSE') "
      "AND a.account_type IN ('INCOME', 'EXPENSE') "
      "GROUP BY td.transaction_type, td.category_id "
      "ORDER BY total_minor DESC",
      variables: [
        Variable<String>(_dateKey(start)),
        Variable<String>(_dateKey(end)),
      ],
      readsFrom: {
        db.journalEntries,
        db.transactionDetails,
        db.postings,
        db.categories,
        db.ledgerAccounts,
      },
    ).get();

    var income = 0;
    var expense = 0;
    final categories = <CategoryReport>[];
    for (final row in rows) {
      final type = row.read<String>('transaction_type');
      final amount = row.read<int>('total_minor');
      if (type == 'INCOME') {
        income += amount;
      } else if (type == 'EXPENSE') {
        expense += amount;
      }
      categories.add(
        CategoryReport(
          name: row.read<String>('category_name'),
          type: type,
          amountMinor: amount,
        ),
      );
    }
    return MonthlyReport(
      year: month.year,
      month: month.month,
      incomeMinor: income,
      expenseMinor: expense,
      categories: categories,
    );
  }

  Future<void> exportTransactionsCsv() async {
    final rows = await db.customSelect(
      "SELECT j.effective_date_iso AS transaction_date, "
      "td.transaction_type AS transaction_type, "
      "p.amount_minor AS amount_minor, p.currency_code AS currency_code, "
      "a.name AS wallet_name, COALESCE(c.name_bn, '') AS category_name, "
      "COALESCE(cp.display_name, '') AS person_name, "
      "COALESCE(j.description, td.note, '') AS note "
      "FROM journal_entries j "
      "INNER JOIN transaction_details td ON td.journal_entry_id = j.id "
      "INNER JOIN postings p ON p.journal_entry_id = j.id "
      "INNER JOIN ledger_accounts a ON a.id = p.account_id AND a.account_type = 'ASSET' AND a.id LIKE 'wallet-%' "
      "LEFT JOIN categories c ON c.id = td.category_id "
      "LEFT JOIN counterparties cp ON cp.id = td.counterparty_id "
      "WHERE j.status = 'POSTED' "
      "ORDER BY j.occurred_at_utc_epoch_ms DESC",
      readsFrom: {
        db.journalEntries,
        db.transactionDetails,
        db.postings,
        db.categories,
        db.counterparties,
        db.ledgerAccounts,
      },
    ).get();

    final lines = <String>[
      [
        'তারিখ',
        'লেনদেনের ধরন',
        'পরিমাণ (পয়সা)',
        'মুদ্রা',
        'ওয়ালেট',
        'ক্যাটাগরি',
        'ব্যক্তি',
        'বিবরণ',
      ].map(_csvCell).join(','),
    ];
    for (final row in rows) {
      lines.add([
        row.read<String>('transaction_date'),
        row.read<String>('transaction_type'),
        row.read<int>('amount_minor').toString(),
        row.read<String>('currency_code'),
        row.read<String>('wallet_name'),
        row.read<String>('category_name'),
        row.read<String>('person_name'),
        row.read<String>('note'),
      ].map(_csvCell).join(','));
    }

    final csv = '\uFEFF${lines.join('\r\n')}';
    final directory = await getTemporaryDirectory();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File('${directory.path}/hisab_bd_transactions_$stamp.csv');
    await file.writeAsString(csv, encoding: utf8, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        title: 'হিসাব BD লেনদেন CSV',
        files: [XFile(file.path)],
      ),
    );
  }

  String _dateKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';
}
