import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../../transactions/data/transaction_repository.dart';

final walletTransactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(ref.watch(appDatabaseProvider));
});

class WalletsScreen extends ConsumerStatefulWidget {
  const WalletsScreen({super.key});

  @override
  ConsumerState<WalletsScreen> createState() => _WalletsScreenState();
}

class _WalletsScreenState extends ConsumerState<WalletsScreen> {
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = ref.read(walletTransactionRepositoryProvider).initialize();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(walletTransactionRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('আমার ওয়ালেট')),
      body: FutureBuilder<void>(
        future: _initialization,
        builder: (context, initialization) {
          if (initialization.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (initialization.hasError) {
            return Center(child: Text('ওয়ালেট চালু করা যায়নি: ${initialization.error}'));
          }
          return StreamBuilder<List<LedgerAccount>>(
            stream: repository.watchWallets(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('ওয়ালেট লোড করা যায়নি: ${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final wallets = snapshot.data!;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(Icons.account_balance_wallet_outlined, size: 32),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('সক্রিয় ওয়ালেট'),
                                Text('${wallets.length}', style: Theme.of(context).textTheme.headlineSmall),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _addWallet,
                            icon: const Icon(Icons.add),
                            label: const Text('যোগ করুন'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...wallets.map((wallet) => _WalletTile(
                        wallet: wallet,
                        repository: repository,
                      )),
                  OutlinedButton.icon(
                    onPressed: wallets.isEmpty ? null : () => _setOpeningBalance(wallets),
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('প্রারম্ভিক ব্যালেন্স সেট করুন'),
                  ),
                  if (wallets.length >= 2) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => _transfer(wallets),
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('ওয়ালেটের মধ্যে টাকা স্থানান্তর'),
                    ),
                  ],
                  if (wallets.length < 2)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('টাকা স্থানান্তরের জন্য অন্তত দুটি ওয়ালেট তৈরি করুন।'),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addWallet() async {
    final nameController = TextEditingController();
    String provider = 'CUSTOM';
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('নতুন ওয়ালেট'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: provider,
                decoration: const InputDecoration(labelText: 'ওয়ালেটের ধরন'),
                items: const [
                  DropdownMenuItem(value: 'BANK', child: Text('ব্যাংক')),
                  DropdownMenuItem(value: 'BKASH', child: Text('বিকাশ')),
                  DropdownMenuItem(value: 'NAGAD', child: Text('নগদ')),
                  DropdownMenuItem(value: 'ROCKET', child: Text('রকেট')),
                  DropdownMenuItem(value: 'CUSTOM', child: Text('অন্যান্য')),
                ],
                onChanged: (value) => setDialogState(() => provider = value ?? 'CUSTOM'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                autofocus: true,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'ওয়ালেটের নাম',
                  hintText: 'যেমন: বেতন অ্যাকাউন্ট',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () {
                if (nameController.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, (nameController.text.trim(), provider));
              },
              child: const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    if (result == null || !mounted) return;
    final id = 'wallet-${DateTime.now().microsecondsSinceEpoch}';
    try {
      await ref.read(walletTransactionRepositoryProvider).createWallet(
            id: id,
            name: result.$1,
            provider: result.$2,
          );
      if (mounted) _showMessage('ওয়ালেট তৈরি হয়েছে');
    } catch (error) {
      if (mounted) _showMessage('ওয়ালেট তৈরি করা যায়নি: $error');
    }
  }

  Future<void> _setOpeningBalance(List<LedgerAccount> wallets) async {
    String walletId = wallets.first.id;
    final amountController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('প্রারম্ভিক ব্যালেন্স'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: walletId,
                  decoration: const InputDecoration(labelText: 'ওয়ালেট'),
                  items: wallets.map((wallet) => DropdownMenuItem(
                    value: wallet.id,
                    child: Text(wallet.name),
                  )).toList(),
                  onChanged: (value) => setDialogState(() => walletId = value ?? walletId),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'বর্তমান ব্যালেন্স', prefixText: '৳ '),
                  validator: (value) {
                    final amount = _parseMinor(value ?? '');
                    return amount == null || amount <= 0 ? 'সঠিক পরিমাণ লিখুন' : null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: const Text('সংরক্ষণ'),
            ),
          ],
        ),
      ),
    );
    final amount = _parseMinor(amountController.text);
    amountController.dispose();
    if (result != true || amount == null || !mounted) return;
    try {
      await ref.read(walletTransactionRepositoryProvider).setOpeningBalance(
            walletId: walletId,
            amountMinor: amount,
          );
      if (mounted) _showMessage('প্রারম্ভিক ব্যালেন্স সংরক্ষণ হয়েছে');
    } catch (error) {
      if (mounted) _showMessage('প্রারম্ভিক ব্যালেন্স সংরক্ষণ করা যায়নি: $error');
    }
  }

  Future<void> _transfer(List<LedgerAccount> wallets) async {
    if (wallets.length < 2) return;
    String fromId = wallets.first.id;
    String toId = wallets[1].id;
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('টাকা স্থানান্তর'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: fromId,
                    decoration: const InputDecoration(labelText: 'যেখান থেকে'),
                    items: wallets.map((w) => DropdownMenuItem(value: w.id, child: Text(w.name))).toList(),
                    onChanged: (value) => setDialogState(() => fromId = value ?? fromId),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: toId,
                    decoration: const InputDecoration(labelText: 'যেখানে'),
                    items: wallets.map((w) => DropdownMenuItem(value: w.id, child: Text(w.name))).toList(),
                    onChanged: (value) => setDialogState(() => toId = value ?? toId),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'টাকার পরিমাণ', prefixText: '৳ '),
                    validator: (value) {
                      final minor = _parseMinor(value ?? '');
                      return minor == null || minor <= 0 ? 'সঠিক পরিমাণ লিখুন' : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteController,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'বিবরণ (ঐচ্ছিক)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () {
                if (fromId == toId) return;
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: const Text('স্থানান্তর করুন'),
            ),
          ],
        ),
      ),
    );
    final amount = _parseMinor(amountController.text);
    final note = noteController.text;
    amountController.dispose();
    noteController.dispose();
    if (result != true || amount == null || !mounted) return;
    try {
      await ref.read(walletTransactionRepositoryProvider).transfer(
            fromWalletId: fromId,
            toWalletId: toId,
            amountMinor: amount,
            description: note,
          );
      if (mounted) _showMessage('টাকা স্থানান্তর হয়েছে');
    } catch (error) {
      if (mounted) _showMessage('স্থানান্তর করা যায়নি: $error');
    }
  }

  int? _parseMinor(String input) {
    final normalized = input.trim().replaceAll(',', '');
    if (!RegExp(r'^\\d+(\\.\\d{1,2})?$').hasMatch(normalized)) return null;
    final parts = normalized.split('.');
    final taka = int.tryParse(parts[0]);
    if (taka == null || taka > 90000000000000000) return null;
    final paisa = parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0'));
    return taka * 100 + paisa;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _WalletTile extends StatelessWidget {
  const _WalletTile({required this.wallet, required this.repository});

  final LedgerAccount wallet;
  final TransactionRepository repository;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(switch (wallet.provider) {
            'BKASH' => Icons.account_balance_wallet,
            'NAGAD' => Icons.payments_outlined,
            'ROCKET' => Icons.rocket_launch_outlined,
            'BANK' => Icons.account_balance,
            _ => Icons.wallet_outlined,
          }),
        ),
        title: Text(wallet.name),
        subtitle: Text(wallet.provider ?? 'নিজস্ব ওয়ালেট'),
        trailing: FutureBuilder<int>(
          future: repository.getWalletBalanceMinor(wallet.id),
          builder: (context, snapshot) => Text(
            '৳${NumberFormat('#,##0.00').format((snapshot.data ?? 0) / 100)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
