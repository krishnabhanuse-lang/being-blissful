import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/supabase_home_repository.dart';
import '../domain/home_models.dart';

final homeRepositoryProvider =
    Provider<HomeRepository>((ref) => SupabaseHomeRepository(ref.watch(supabaseClientProvider)));

final homeDashboardProvider = FutureProvider<HomeDashboard>((ref) async {
  ref.watch(authUserIdProvider); // reload when the user changes
  return ref.watch(homeRepositoryProvider).load();
});
