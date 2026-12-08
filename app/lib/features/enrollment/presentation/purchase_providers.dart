import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../data/supabase_purchase_repository.dart';
import '../domain/purchase.dart';

final purchaseRepositoryProvider =
    Provider<PurchaseRepository>((ref) => SupabasePurchaseRepository(ref.watch(supabaseClientProvider)));

final myPurchaseRequestsProvider = FutureProvider.autoDispose.family<List<PurchaseRequest>, String>(
    (ref, courseId) => ref.watch(purchaseRepositoryProvider).myRequests(courseId));

/// Latest request that is still relevant to show (pending or the last decision).
PurchaseRequest? latestRelevant(List<PurchaseRequest> list) =>
    list.where((r) => r.status != PurchaseStatus.cancelled).firstOrNull;
