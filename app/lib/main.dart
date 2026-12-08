import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..boot(),
      child: const AidpApp(),
    ),
  );
}

class AidpApp extends StatelessWidget {
  const AidpApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MaterialApp(
      title: 'AI-DP',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: app.themeMode,
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child:
            app.isAuthenticated ? const HomeShell() : const LoginScreen(),
      ),
    );
  }
}
