import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../auth/presentation/auth_providers.dart';

/// Avatar button in tab app bars; opens the profile screen.
class ProfileAction extends ConsumerWidget {
  const ProfileAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProfileProvider).valueOrNull;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        key: const Key('profileAction'),
        customBorder: const CircleBorder(),
        onTap: () => context.push(Routes.profile),
        child: UserAvatar(url: p?.avatarUrl, initials: p?.initials ?? '?', radius: 17),
      ),
    );
  }
}
