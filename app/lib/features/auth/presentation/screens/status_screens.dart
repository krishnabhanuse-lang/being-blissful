import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/brand_logo.dart';
import '../auth_controller.dart';
import '../auth_providers.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BrandLogo(),
            SizedBox(height: 24),
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
        ),
      );
}

/// Shown when an admin has suspended the account, or the profile could not load.
class AccountProblemScreen extends ConsumerWidget {
  const AccountProblemScreen({super.key, required this.blocked});
  final bool blocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(blocked ? Icons.lock_outline : Icons.wifi_off, size: 56, color: AppColors.royalGold),
            const SizedBox(height: 16),
            Text(blocked ? 'Account suspended' : 'Could not load your account',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              blocked
                  ? 'Your account has been suspended. Please contact BEING BLISSFUL™ support.'
                  : 'Please check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.mistGrey),
            ),
            const SizedBox(height: 24),
            if (!blocked)
              FilledButton(
                  onPressed: () => ref.invalidate(myProfileProvider), child: const Text('Try again')),
            TextButton(
              onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
              child: const Text('Log out'),
            ),
          ]),
        ),
      ),
    );
  }
}
