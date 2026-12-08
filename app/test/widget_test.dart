import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:aidp/state/app_state.dart';
import 'package:aidp/screens/login_screen.dart';
import 'package:aidp/theme/app_theme.dart';

void main() {
  testWidgets('shows login screen when unauthenticated', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: MaterialApp(theme: AppTheme.light(), home: const LoginScreen()),
      ),
    );
    // The sign-in CTA and pilot-account hint should render.
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('AI-DP'), findsWidgets);
  });
}
