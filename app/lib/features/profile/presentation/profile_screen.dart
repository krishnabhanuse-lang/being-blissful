import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/domain/indian_phone.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../auth/presentation/auth_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.deepInk,
        title: const Text('Log out?'),
        content: const Text('You will need an OTP to sign in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Log out')),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProfileProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Center(child: UserAvatar(url: p.avatarUrl, initials: p.initials, radius: 48)),
                const SizedBox(height: 16),
                Center(child: Text(p.fullName, style: Theme.of(context).textTheme.titleLarge)),
                const SizedBox(height: 24),
                Card(
                  child: Column(children: [
                    ListTile(
                      leading: const Icon(Icons.phone_android, color: AppColors.royalGold),
                      title: Text(p.phone != null ? IndianPhone.pretty(p.phone!) : '-'),
                    ),
                    ListTile(
                      leading: const Icon(Icons.email_outlined, color: AppColors.royalGold),
                      title: Text(p.email ?? 'No email added'),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  key: const Key('logoutButton'),
                  onPressed: () => _confirmLogout(context, ref),
                  icon: const Icon(Icons.logout),
                  label: const Text('Log out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.champagne,
                    side: const BorderSide(color: AppColors.royalGold),
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
              ],
            ),
    );
  }
}
