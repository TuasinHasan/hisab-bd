import 'package:drift/drift.dart' show QueryRow;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database_provider.dart';
import '../data/transaction_repository.dart';

final historyRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(ref.watch(appDatabaseProvider));
});

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String? _type;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(historyRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('সব লেনদেন')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'বিবরণ দিয়ে খুঁজুন',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close),
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ALL', label: Text('সব')),
                ButtonSegment(value: 'INCOME', label: Text('আয়')),
                ButtonSegment(value: 'EXPENSE', label: Text('খরচ')),
              ],
              selected: {_type ?? 'ALL'},
              onSelectionChanged: (selected) {
                setState(() => _type = selected.first == 'ALL' ? null : selected.first);
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: StreamBuilder<List<QueryRow>>(
              stream: repository.watchAllTransactions(
                type: _type,
                search: _searchController.text.trim().isEmpty
                    ? null
                    : _searchController.text.trim(),
              ),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('লেনদেন লোড করা যায়নি: ${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rows = snapshot.data!;
                if (rows.isEmpty) {
                  return const Center(child: Text('কোনো লেনদেন পাওয়া যায়নি'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: rows.length,
                  itemBuilder: (context, index) => _TransactionTile(
                    row: rows[index],
                    onReverse: () => _reverse(rows[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reverse(QueryRow row) async {
    final id = row.read<String>('id');
    final description = row.readNullable<String>('description') ?? 'এই লেনদেন';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('লেনদেন বাতিল করবেন?'),
        content: Text('$description-এর বিপরীত হিসাব তৈরি হবে। মূল লেনদেন মুছে ফেলা হবে না।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('ফিরে যান'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('বাতিল করুন'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(historyRepositoryProvider).reverseTransaction(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('বিপরীত লেনদেন সংরক্ষণ হয়েছে')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('লেনদেন বাতিল করা যায়নি: $error')),
        );
      }
    }
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.row, required this.onReverse});

  final QueryRow row;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    final type = row.read<String>('entry_type');
    final effect = row.read<int>('cash_effect_minor');
    final transfer = type == 'TRANSFER';
    final outgoing = effect < 0;
    final reversed = row.readNullable<String>('reversal_of_id') != null;
    final hasReversal = row.read<int>('has_reversal') != 0;
    final amount = row.read<int>('amount_minor') / 100;
    final date = row.read<String>('effective_date_iso');
    final description = row.readNullable<String>('description');
    final category = row.read<String>('category_name');
    final person = row.read<String>('person_name');
    final title = description?.isNotEmpty == true
        ? description!
        : person.isNotEmpty
            ? person
            : category.isNotEmpty
                ? category
                : _typeLabel(type);
    final subtitleParts = [date, _typeLabel(type)];
    if (category.isNotEmpty) subtitleParts.add(category);
    if (person.isNotEmpty) subtitleParts.add(person);
    final color = transfer
        ? Colors.blue
        : outgoing
            ? Colors.red
            : Colors.green;
    final prefix = transfer ? '↔' : outgoing ? '−' : '+';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: .10),
          child: Icon(
            transfer
                ? Icons.swap_horiz
                : outgoing
                    ? Icons.south_west
                    : Icons.north_east,
            color: color,
          ),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitleParts.join(' • '), maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$prefix৳${amount.toStringAsFixed(2)}',
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
            if (!reversed && !hasReversal && type != 'REVERSAL')
              IconButton(
                tooltip: 'বাতিল করুন',
                onPressed: onReverse,
                icon: const Icon(Icons.undo, size: 20),
              ),
          ],
        ),
      ),
    );
  }

  String _typeLabel(String type) => switch (type) {
        'INCOME' => 'আয়',
        'EXPENSE' => 'খরচ',
        'TRANSFER' => 'স্থানান্তর',
        'MONEY_GIVEN' => 'টাকা দিয়েছেন',
        'MONEY_RECEIVED' => 'টাকা নিয়েছেন',
        'REPAYMENT_RECEIVED' => 'পাওনা ফেরত',
        'REPAYMENT_PAID' => 'দেনা পরিশোধ',
        'REVERSAL' => 'বাতিল',
        'OPENING_BALANCE' => 'প্রারম্ভিক ব্যালেন্স',
        _ => type,
      };
}
