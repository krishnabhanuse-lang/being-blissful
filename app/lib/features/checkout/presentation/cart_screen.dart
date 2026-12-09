import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/course_thumbnail.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/gold_button.dart';
import '../../courses/domain/course_models.dart';
import 'checkout_providers.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  Future<void> _pay(BuildContext context, WidgetRef ref, List<CourseListItem> items) async {
    final message = await ref.read(checkoutControllerProvider.notifier).pay([for (final c in items) c.id]);
    if (!context.mounted) return;
    final state = ref.read(checkoutControllerProvider);
    if (state.hasError) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(state.error!).message)));
    } else if (message != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } else if (state.valueOrNull == true) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppColors.deepInk,
          icon: const Icon(Icons.verified, color: AppColors.royalGold, size: 48),
          title: const Text('Payment successful'),
          content: Text(items.length == 1
              ? 'You are now enrolled in ${items.first.title}. Enjoy learning!'
              : 'You are now enrolled in ${items.length} courses. Enjoy learning!'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Start learning'))],
        ),
      );
      if (context.mounted) {
        items.length == 1 ? context.go(Routes.course(items.first.id)) : context.go(Routes.courses);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartItemsProvider);
    final paying = ref.watch(checkoutControllerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(title: const Text('My cart')),
      body: AsyncValueView<List<CourseListItem>>(
        value: cart,
        onRetry: () => ref.invalidate(cartIdsProvider),
        data: (items) {
          if (items.isEmpty) {
            return ListView(children: [
              const SizedBox(height: 80),
              const EmptyState(
                  icon: Icons.shopping_cart_outlined,
                  title: 'Your cart is empty',
                  message: 'Browse courses and tap “Add to cart”.'),
              const SizedBox(height: 16),
              Center(
                  child: OutlinedButton(
                      onPressed: () => context.go(Routes.courses), child: const Text('Browse courses'))),
            ]);
          }
          final total = items.fold<num>(0, (s, c) => s + c.priceInr);
          return Column(children: [
            Expanded(
              child: ListView.separated(
                key: const Key('cartList'),
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (_, i) {
                  final c = items[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(children: [
                        SizedBox(width: 96, child: CourseThumbnail(url: c.thumbnailUrl, radius: 8)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            const SizedBox(height: 4),
                            Text(Fmt.inr(c.priceInr),
                                style: const TextStyle(color: AppColors.champagne, fontWeight: FontWeight.w700)),
                            if (c.accessDays != null)
                              Text('${c.accessDays} days access',
                                  style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                          ]),
                        ),
                        IconButton(
                          key: Key('remove-${c.id}'),
                          tooltip: 'Remove',
                          onPressed: paying ? null : () => ref.read(cartControllerProvider).remove(c.id),
                          icon: const Icon(Icons.delete_outline, color: AppColors.mistGrey),
                        ),
                      ]),
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                decoration: BoxDecoration(
                  color: AppColors.deepInk,
                  border: Border(top: BorderSide(color: AppColors.royalGold.withValues(alpha: 0.3))),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                      child: Text('Total (${items.length} course${items.length == 1 ? '' : 's'})',
                          overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.mistGrey)),
                    ),
                    const SizedBox(width: 8),
                    Text(Fmt.inr(total),
                        key: const Key('cartTotal'),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.champagne)),
                  ]),
                  const SizedBox(height: 12),
                  GoldButton(
                    key: const Key('payNow'),
                    label: 'Pay ${Fmt.inr(total)} securely',
                    loading: paying,
                    onPressed: () => _pay(context, ref, items),
                  ),
                  const SizedBox(height: 8),
                  const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.lock, size: 14, color: AppColors.mistGrey),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text('UPI, cards, netbanking & wallets via Razorpay',
                          style: TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                    ),
                  ]),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
