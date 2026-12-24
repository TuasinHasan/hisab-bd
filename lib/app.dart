import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/security/app_lock_gate.dart';

import 'features/dashboard/presentation/dashboard_screen.dart';
import 'features/wallets/presentation/wallets_screen.dart';
import 'features/people/presentation/people_screen.dart';
import 'features/reports/presentation/reports_screen.dart';
import 'features/settings/presentation/settings_screen.dart';
import 'features/transactions/presentation/transactions_screen.dart';

final GoRouter appRouter = GoRouter(
  routes: <RouteBase>[
    GoRoute(path: '/', builder: (context, state) => const DashboardScreen()),
    GoRoute(path: '/wallets', builder: (context, state) => const WalletsScreen()),
    GoRoute(path: '/people', builder: (context, state) => const PeopleScreen()),
    GoRoute(path: '/reports', builder: (context, state) => const ReportsScreen()),
    GoRoute(path: '/settings', builder: (context, state) => const SettingsScreen()),
    GoRoute(path: '/transactions', builder: (context, state) => const TransactionsScreen()),
  ],
);

class ExpenseApp extends StatelessWidget {
  const ExpenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    const brandGreen = Color(0xFF176B55);
    return MaterialApp.router(
      title: 'হিসাব BD',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: brandGreen),
        scaffoldBackgroundColor: const Color(0xFFF7F9F8),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF7F9F8),
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
        ),
      ),
      routerConfig: appRouter,
      builder: (context, child) => AppLockGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
