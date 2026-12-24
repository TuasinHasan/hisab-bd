import 'package:drift/drift.dart' show QueryRow;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database_provider.dart';
import '../../transactions/data/transaction_repository.dart';

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(ref.watch(appDatabaseProvider));
});

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = ref.read(transactionRepositoryProvider).initialize();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(transactionRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('হিসাব BD', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'সেটিংস',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: 'রিপোর্ট',
            onPressed: () => context.push('/reports'),
            icon: const Icon(Icons.bar_chart_outlined),
          ),
          IconButton(
            tooltip: 'দেনা-পাওনা',
            onPressed: () => context.push('/people'),
            icon: const Icon(Icons.people_alt_outlined),
          ),
          IconButton(
            tooltip: 'আমার ওয়ালেট',
            onPressed: () => context.push('/wallets'),
            icon: const Icon(Icons.account_balance_wallet_outlined),
          ),
        ],
      ),
      body: FutureBuilder<void>(
        future: _initialization,
        builder: (context, initialization) {
          if (initialization.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (initialization.hasError) {
            return Center(child: Text('ডেটাবেজ চালু করা যায়নি: ${initialization.error}'));
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                _BalanceCard(repository: repository),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(child: _ActionButton(
                      icon: Icons.remove_circle_outline,
                      label: 'খরচ যোগ',
                      color: const Color(0xFFB54745),
                      onTap: () => _openAddTransaction(context, repository, true),
                    )),
                    const SizedBox(width: 12),
                    Expanded(child: _ActionButton(
                      icon: Icons.add_circle_outline,
                      label: 'আয় যোগ',
                      color: const Color(0xFF16845B),
                      onTap: () => _openAddTransaction(context, repository, false),
                    )),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Expanded(
                      child: Text('সাম্প্রতিক লেনদেন',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () => context.push('/transactions'),
                      child: const Text('সব দেখুন'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<QueryRow>>(
                  stream: repository.watchRecentTransactions(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text('লেনদেন লোড করা যায়নি: ${snapshot.error}');
                    }
                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const _EmptyTransactions();
                    }
                    return Column(
                      children: snapshot.data!.map((row) {
                        final type = row.read<String>('entry_type');
                        final cashEffect = row.read<int>('cash_effect_minor');
                        final transfer = type == 'TRANSFER';
                        final expense = cashEffect < 0;
                        final amount = row.read<int>('amount_minor') / 100;
                        final amountColor = transfer
                            ? Colors.blue.shade700
                            : expense
                                ? Colors.red.shade700
                                : Colors.green.shade700;
                        final amountPrefix = transfer ? '↔' : expense ? '−' : '+';
                        final date = row.read<String>('effective_date_iso');
                        final note = row.readNullable<String>('description') ??
                            (expense ? 'খরচ' : 'আয়');
                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: (transfer ? Colors.blue : expense ? Colors.red : Colors.green).withValues(alpha: .10),
                              child: Icon(transfer ? Icons.swap_horiz : expense ? Icons.south_west : Icons.north_east,
                                  color: transfer ? Colors.blue : expense ? Colors.red : Colors.green),
                            ),
                            title: Text(note, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(date),
                            trailing: Text(
                              '$amountPrefix৳${amount.toStringAsFixed(2)}',
                              style: TextStyle(
                                color: amountColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddTransaction(context, repository, true),
        icon: const Icon(Icons.add),
        label: const Text('লেনদেন যোগ'),
      ),
    );
  }

  Future<void> _openAddTransaction(
    BuildContext context,
    TransactionRepository repository,
    bool expense,
  ) async {
    final wallets = await repository.getWallets();
    if (!context.mounted || wallets.isEmpty) return;
    String walletId = wallets.first.id;
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    String category = expense ? 'category-food' : 'category-income';
    final formKey = GlobalKey<FormState>();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(expense ? 'নতুন খরচ' : 'নতুন আয়',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                TextFormField(
                  controller: amountController,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'টাকার পরিমাণ',
                    prefixText: '৳ ',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final minor = _parseMinor(value ?? '');
                    return minor == null || minor <= 0 ? 'সঠিক টাকার পরিমাণ লিখুন' : null;
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: walletId,
                  decoration: const InputDecoration(labelText: 'ওয়ালেট', border: OutlineInputBorder()),
                  items: wallets.map((wallet) => DropdownMenuItem(value: wallet.id, child: Text(wallet.name))).toList(),
                  onChanged: (value) => setSheetState(() => walletId = value ?? walletId),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'ক্যাটাগরি', border: OutlineInputBorder()),
                  items: (expense
                      ? const {'category-food': 'খাবার', 'category-transport': 'যাতায়াত', 'category-other': 'অন্যান্য'}
                      : const {'category-income': 'অন্যান্য আয়'})
                      .entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (value) => setSheetState(() => category = value!),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteController,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'বিবরণ (ঐচ্ছিক)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    try {
                      await repository.addTransaction(
                        amountMinor: _parseMinor(amountController.text)!,
                        isExpense: expense,
                        description: noteController.text,
                        categoryId: category,
                        walletId: walletId,
                      );
                      if (sheetContext.mounted) Navigator.pop(sheetContext, true);
                    } catch (error) {
                      if (sheetContext.mounted) {
                        ScaffoldMessenger.of(sheetContext).showSnackBar(
                          SnackBar(content: Text('সংরক্ষণ করা যায়নি: $error')),
                        );
                      }
                    }
                  },
                  child: const Text('সংরক্ষণ করুন'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    amountController.dispose();
    noteController.dispose();
    if (saved == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(this.context).showSnackBar(
        const SnackBar(content: Text('লেনদেন সংরক্ষণ হয়েছে')),
      );
    }
  }

  int? _parseMinor(String input) {
    final normalized = input.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(normalized)) return null;
    final parts = normalized.split('.');
    final taka = int.tryParse(parts[0]);
    final paisa = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
    if (taka == null || taka > 90000000000000000) return null;
    return taka * 100 + paisa;
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.repository});
  final TransactionRepository repository;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: repository.getCashBalanceMinor(),
      builder: (context, snapshot) {
        final balance = (snapshot.data ?? 0) / 100;
        return Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFF125C48), Color(0xFF218568)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('মোট নগদ ব্যালেন্স', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Text('৳${NumberFormat('#,##0.00').format(balance)}',
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 18),
              const Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined, color: Colors.white70),
                  SizedBox(width: 8),
                  Text('Cash wallet', style: TextStyle(color: Colors.white70)),
                  Spacer(),
                  Text('BDT', style: TextStyle(color: Colors.white70)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    onPressed: onTap,
    icon: Icon(icon, color: color),
    label: Text(label),
    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
  );
}

class _EmptyTransactions extends StatelessWidget {
  const _EmptyTransactions();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Column(
      children: [
        Icon(Icons.receipt_long_outlined, size: 42),
        SizedBox(height: 8),
        Text('এখনো কোনো লেনদেন নেই'),
        Text('আয় বা খরচ যোগ করে শুরু করুন', style: TextStyle(color: Colors.grey)),
      ],
    ),
  );
}
