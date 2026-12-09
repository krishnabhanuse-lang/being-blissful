import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../activity/activity_repository.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../courses/domain/course_models.dart';
import '../../courses/presentation/courses_providers.dart';
import '../data/razorpay_gateway.dart';
import '../data/supabase_checkout_repository.dart';
import '../domain/checkout.dart';

final cartRepositoryProvider =
    Provider<CartRepository>((ref) => SupabaseCartRepository(ref.watch(supabaseClientProvider)));
final checkoutRepositoryProvider =
    Provider<CheckoutRepository>((ref) => SupabaseCheckoutRepository(ref.watch(supabaseClientProvider)));
final paymentGatewayProvider = Provider<PaymentGateway>((ref) => RazorpayGateway());

/// Course ids in the cart (signed-in student).
final cartIdsProvider = FutureProvider<List<String>>((ref) {
  ref.watch(authUserIdProvider);
  return ref.watch(cartRepositoryProvider).cartCourseIds();
});

/// Cart courses with prices, dropping anything already owned or free.
final cartItemsProvider = FutureProvider<List<CourseListItem>>((ref) async {
  final ids = await ref.watch(cartIdsProvider.future);
  final catalogue = await ref.watch(catalogueProvider.future);
  final byId = {for (final c in catalogue) c.id: c};
  return [for (final id in ids) if (byId[id] != null && !byId[id]!.hasAccess) byId[id]!];
});

final myOrdersProvider = FutureProvider.autoDispose<List<OrderRecord>>(
    (ref) => ref.watch(checkoutRepositoryProvider).myOrders());

class CartController {
  CartController(this.ref);
  final Ref ref;

  Future<void> add(String courseId) async {
    await ref.read(cartRepositoryProvider).add(courseId);
    ref.invalidate(cartIdsProvider);
  }

  Future<void> remove(String courseId) async {
    await ref.read(cartRepositoryProvider).remove(courseId);
    ref.invalidate(cartIdsProvider);
  }
}

final cartControllerProvider = Provider<CartController>(CartController.new);

/// Runs checkout: create order on the server → Razorpay sheet → verify on the server.
/// State: null = idle; data(true) = paid & enrolled.
class CheckoutController extends AutoDisposeAsyncNotifier<bool> {
  @override
  Future<bool> build() async => false;

  /// Returns null on success, or a message to show (cancelled / failed).
  Future<String?> pay(List<String> courseIds) async {
    if (courseIds.isEmpty) return 'Your cart is empty.';
    final activity = ref.read(activityRepositoryProvider);
    state = const AsyncLoading();
    try {
      final order = await ref.read(checkoutRepositoryProvider).createOrder(courseIds);
      activity.log('checkout_started', meta: {'courses': courseIds.length, 'amount_inr': order.amountPaise / 100});
      final outcome = await ref.read(paymentGatewayProvider).pay(order);
      switch (outcome) {
        case PaymentFailed(:final message, :final cancelled):
          activity.log(cancelled ? 'checkout_cancelled' : 'checkout_failed', meta: {'message': message});
          state = const AsyncData(false);
          return message;
        case PaymentSucceeded():
          await ref.read(checkoutRepositoryProvider).verifyPayment(outcome);
      }
      ref.invalidate(cartIdsProvider);
      ref.invalidate(catalogueProvider);
      for (final id in courseIds) {
        invalidateLearningState(ref.invalidate, id);
      }
      state = const AsyncData(true);
      return null;
    } catch (e, st) {
      state = AsyncError(e, st);
      return null;
    }
  }
}

final checkoutControllerProvider =
    AutoDisposeAsyncNotifierProvider<CheckoutController, bool>(CheckoutController.new);
