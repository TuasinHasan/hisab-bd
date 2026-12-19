import 'package:flutter/material.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('খরচ হিসাব')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.account_balance_wallet_outlined, size: 56),
              SizedBox(height: 16),
              Text(
                'Starter Project প্রস্তুত',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 8),
              Text('পরবর্তী ধাপে Wallet ও Ledger Core যুক্ত হবে।'),
            ],
          ),
        ),
      ),
    );
  }
}
