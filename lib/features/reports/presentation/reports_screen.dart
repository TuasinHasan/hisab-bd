import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database_provider.dart';
import '../data/report_repository.dart';

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return ReportRepository(ref.watch(appDatabaseProvider));
});

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late DateTime _selectedMonth;

  static const _monthNames = [
    'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
    'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(reportRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('মাসিক রিপোর্ট'),
        actions: [
          IconButton(
            tooltip: 'CSV এক্সপোর্ট',
            onPressed: _exportCsv,
            icon: const Icon(Icons.file_download_outlined),
          ),
        ],
      ),
      body: FutureBuilder<MonthlyReport>(
        key: ValueKey('${_selectedMonth.year}-${_selectedMonth.month}'),
        future: repository.getMonthlyReport(_selectedMonth),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('রিপোর্ট তৈরি করা যায়নি: ${snapshot.error}'));
          }
          final report = snapshot.data!;
          final maxCategory = report.categories.fold<int>(
            0,
            (max, item) => item.amountMinor > max ? item.amountMinor : max,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              _MonthSelector(
                label: '${_monthNames[_selectedMonth.month - 1]} ${_selectedMonth.year}',
                onPrevious: () => _changeMonth(-1),
                onNext: _selectedMonth.year == DateTime.now().year &&
                        _selectedMonth.month == DateTime.now().month
                    ? null
                    : () => _changeMonth(1),
              ),
              const SizedBox(height: 12),
              _SummaryCard(
                income: report.incomeMinor,
                expense: report.expenseMinor,
                net: report.netMinor,
              ),
              const SizedBox(height: 20),
              Text('ক্যাটাগরি অনুযায়ী হিসাব',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (report.categories.isEmpty)
                const Card(
                  elevation: 0,
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('এই মাসে কোনো আয় বা খরচ নেই')),
                  ),
                )
              else
                ...report.categories.map((item) {
                  final amount = item.amountMinor / 100;
                  final max = maxCategory == 0 ? 1 : maxCategory;
                  final color = item.type == 'INCOME' ? Colors.green : Colors.red;
                  return Card(
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                              Text(
                                '${item.type == 'INCOME' ? '+' : '−'}৳${NumberFormat('#,##0.00').format(amount)}',
                                style: TextStyle(color: color, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: item.amountMinor / max,
                            color: color,
                            backgroundColor: color.withValues(alpha: .10),
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _exportCsv,
                icon: const Icon(Icons.download),
                label: const Text('সব লেনদেন CSV হিসেবে এক্সপোর্ট'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    });
  }

  Future<void> _exportCsv() async {
    try {
      await ref.read(reportRepositoryProvider).exportTransactionsCsv();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('CSV শেয়ার করার জন্য প্রস্তুত হয়েছে')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV এক্সপোর্ট করা যায়নি: $error')),
        );
      }
    }
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });

  final String label;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      child: Row(
        children: [
          IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Text(label, textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right)),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.income,
    required this.expense,
    required this.net,
  });

  final int income;
  final int expense;
  final int net;

  @override
  Widget build(BuildContext context) {
    final positive = net >= 0;
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            _SummaryLine(label: 'মোট আয়', amount: income, color: Colors.green),
            const SizedBox(height: 12),
            _SummaryLine(label: 'মোট খরচ', amount: expense, color: Colors.red),
            const Divider(height: 24),
            _SummaryLine(
              label: 'নিট সঞ্চয় / ঘাটতি',
              amount: net.abs(),
              prefix: positive ? '+' : '−',
              color: positive ? Colors.green : Colors.red,
              bold: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.amount,
    required this.color,
    this.prefix = '',
    this.bold = false,
  });

  final String label;
  final int amount;
  final Color color;
  final String prefix;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.normal))),
        Text(
          '$prefix৳${NumberFormat('#,##0.00').format(amount / 100)}',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
