import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/app_database_provider.dart';
import '../data/debt_repository.dart';

final debtRepositoryProvider = Provider<DebtRepository>((ref) {
  return DebtRepository(ref.watch(appDatabaseProvider));
});

class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _initialization = ref.read(debtRepositoryProvider).initialize();
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(debtRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('দেনা-পাওনা')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addPerson,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('ব্যক্তি যোগ'),
      ),
      body: FutureBuilder<void>(
        future: _initialization,
        builder: (context, initialization) {
          if (initialization.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (initialization.hasError) {
            return Center(child: Text('দেনা-পাওনা চালু করা যায়নি: ${initialization.error}'));
          }
          return StreamBuilder<List<Counterparty>>(
            stream: repository.watchPeople(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('ব্যক্তিদের তালিকা লোড করা যায়নি: ${snapshot.error}'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final people = snapshot.data!;
              if (people.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_outline, size: 48),
                        SizedBox(height: 12),
                        Text('এখনো কাউকে যোগ করা হয়নি'),
                        Text('ব্যক্তি যোগ করে দেনা-পাওনা হিসাব রাখুন'),
                      ],
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                children: people.map((person) => _PersonCard(
                  person: person,
                  repository: repository,
                  onRecord: (kind) => _record(person, kind),
                )).toList(),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _addPerson() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final result = await showDialog<(String, String?)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('নতুন ব্যক্তি'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'নাম'),
            ),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'মোবাইল নম্বর (ঐচ্ছিক)'),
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
              if (nameController.text.trim().isNotEmpty) {
                Navigator.pop(dialogContext, (
                  nameController.text.trim(),
                  phoneController.text.trim().isEmpty ? null : phoneController.text.trim(),
                ));
              }
            },
            child: const Text('সংরক্ষণ'),
          ),
        ],
      ),
    );
    nameController.dispose();
    phoneController.dispose();
    if (result == null || !mounted) return;
    try {
      await ref.read(debtRepositoryProvider).addPerson(
            id: 'person-${DateTime.now().microsecondsSinceEpoch}',
            name: result.$1,
            phone: result.$2,
          );
      if (mounted) _showMessage('ব্যক্তি যোগ হয়েছে');
    } catch (error) {
      if (mounted) _showMessage('যোগ করা যায়নি: $error');
    }
  }

  Future<void> _record(Counterparty person, String initialKind) async {
    String kind = initialKind;
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(person.displayName),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'লেনদেনের ধরন'),
                    items: const [
                      DropdownMenuItem(value: 'MONEY_GIVEN', child: Text('আমি টাকা দিয়েছি')),
                      DropdownMenuItem(value: 'MONEY_RECEIVED', child: Text('আমি টাকা নিয়েছি')),
                      DropdownMenuItem(value: 'REPAYMENT_RECEIVED', child: Text('পাওনা টাকা ফেরত পেয়েছি')),
                      DropdownMenuItem(value: 'REPAYMENT_PAID', child: Text('দেনা টাকা ফেরত দিয়েছি')),
                    ],
                    onChanged: (value) => setDialogState(() => kind = value ?? kind),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'টাকার পরিমাণ', prefixText: '৳ '),
                    validator: (value) {
                      final amount = _parseMinor(value ?? '');
                      return amount == null || amount <= 0 ? 'সঠিক পরিমাণ লিখুন' : null;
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
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: const Text('সংরক্ষণ'),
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
    final repo = ref.read(debtRepositoryProvider);
    try {
      switch (kind) {
        case 'MONEY_GIVEN':
          await repo.recordMoneyGiven(personId: person.id, amountMinor: amount, note: note);
        case 'MONEY_RECEIVED':
          await repo.recordMoneyReceived(personId: person.id, amountMinor: amount, note: note);
        case 'REPAYMENT_RECEIVED':
          await repo.receiveRepayment(personId: person.id, amountMinor: amount, note: note);
        case 'REPAYMENT_PAID':
          await repo.payRepayment(personId: person.id, amountMinor: amount, note: note);
      }
      if (mounted) _showMessage('লেনদেন সংরক্ষণ হয়েছে');
    } catch (error) {
      if (mounted) _showMessage('লেনদেন সংরক্ষণ করা যায়নি: $error');
    }
  }

  int? _parseMinor(String input) {
    final normalized = input.trim().replaceAll(',', '');
    if (!RegExp(r'^\d+(\.\d{1,2})?.hasMatch(normalized)) return null;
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

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.repository,
    required this.onRecord,
  });

  final Counterparty person;
  final DebtRepository repository;
  final ValueChanged<String> onRecord;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person_outline)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (person.phone != null) Text(person.phone!),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'লেনদেন যোগ করুন',
                  onSelected: onRecord,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'MONEY_GIVEN', child: Text('আমি টাকা দিয়েছি')),
                    PopupMenuItem(value: 'MONEY_RECEIVED', child: Text('আমি টাকা নিয়েছি')),
                    PopupMenuItem(value: 'REPAYMENT_RECEIVED', child: Text('পাওনা ফেরত পেয়েছি')),
                    PopupMenuItem(value: 'REPAYMENT_PAID', child: Text('দেনা ফেরত দিয়েছি')),
                  ],
                ),
              ],
            ),
            const Divider(),
            FutureBuilder<(int, int)>(
              future: Future.wait([
                repository.getReceivableBalanceMinor(person.id),
                repository.getPayableBalanceMinor(person.id),
              ]).then((values) => (values[0], values[1])),
              builder: (context, snapshot) {
                final receivable = (snapshot.data?.$1 ?? 0) / 100;
                final payable = (snapshot.data?.$2 ?? 0) / 100;
                return Row(
                  children: [
                    Expanded(child: _BalanceLabel(label: 'পাওনা', amount: receivable, color: Colors.green)),
                    Expanded(child: _BalanceLabel(label: 'দেনা', amount: payable, color: Colors.red)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceLabel extends StatelessWidget {
  const _BalanceLabel({required this.label, required this.amount, required this.color});

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        Text(
          '৳${NumberFormat('#,##0.00').format(amount)}',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
).hasMatch(normalized)) return null;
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

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.person,
    required this.repository,
    required this.onRecord,
  });

  final Counterparty person;
  final DebtRepository repository;
  final ValueChanged<String> onRecord;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                const CircleAvatar(child: Icon(Icons.person_outline)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (person.phone != null) Text(person.phone!),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'লেনদেন যোগ করুন',
                  onSelected: onRecord,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'MONEY_GIVEN', child: Text('আমি টাকা দিয়েছি')),
                    PopupMenuItem(value: 'MONEY_RECEIVED', child: Text('আমি টাকা নিয়েছি')),
                    PopupMenuItem(value: 'REPAYMENT_RECEIVED', child: Text('পাওনা ফেরত পেয়েছি')),
                    PopupMenuItem(value: 'REPAYMENT_PAID', child: Text('দেনা ফেরত দিয়েছি')),
                  ],
                ),
              ],
            ),
            const Divider(),
            FutureBuilder<(int, int)>(
              future: Future.wait([
                repository.getReceivableBalanceMinor(person.id),
                repository.getPayableBalanceMinor(person.id),
              ]).then((values) => (values[0], values[1])),
              builder: (context, snapshot) {
                final receivable = (snapshot.data?.$1 ?? 0) / 100;
                final payable = (snapshot.data?.$2 ?? 0) / 100;
                return Row(
                  children: [
                    Expanded(child: _BalanceLabel(label: 'পাওনা', amount: receivable, color: Colors.green)),
                    Expanded(child: _BalanceLabel(label: 'দেনা', amount: payable, color: Colors.red)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BalanceLabel extends StatelessWidget {
  const _BalanceLabel({required this.label, required this.amount, required this.color});

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        Text(
          '৳${NumberFormat('#,##0.00').format(amount)}',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
