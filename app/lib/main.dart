import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Env.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  // Session is persisted securely by supabase_flutter and refreshed automatically.
  await Supabase.initialize(url: Env.supabaseUrl, publishableKey: Env.supabaseKey);
  // Firebase.initializeApp() is added in Phase 9.
  runApp(const ProviderScope(child: BeingBlissfulApp()));
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();
  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'App not configured.\nBuild with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=...',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
