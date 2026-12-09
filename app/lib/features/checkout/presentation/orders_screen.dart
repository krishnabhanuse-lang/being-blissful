import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state.dart';
import '../../courses/presentation/courses_providers.dart';
import '../domain/checkout.dart';
import 'checkout_providers.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = {for (final c in ref.watch(catalogueProvider).valueOrNull ?? const []) c.id: c.title};
    return Scaffold(
      appBar: AppBar(title: const Text('My orders')),
      body: AsyncValueView<List<OrderRecord>>(
        value: ref.watch(myOrdersProvider),
        onRetry: () => ref.invalidate(myOrdersProvider),
        data: (orders) => orders.isEmpty
            ? const EmptyState(icon: Icons.receipt_long_outlined, title: 'No orders yet', message: 'Your course purchases will appear here.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final o = orders[i];
                  final (label, color) = switch (o.status) {
                    OrderStatus.paid => ('Paid', Colors.greenAccent),
                    OrderStatus.failed => ('Failed', AppColors.error),
                    OrderStatus.created => ('Not completed', AppColors.mistGrey),
                  };
                  return Card(
                    child: ListTile(
                      title: Text(o.courseIds.map((id) => titles[id] ?? 'Course').join(', '),
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${Fmt.dayMonth(o.createdAt)} · ${o.paymentId ?? 'no payment'}',
                          style: const TextStyle(color: AppColors.mistGrey, fontSize: 12)),
                      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(Fmt.inr(o.amountInr), style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(label, style: TextStyle(color: color, fontSize: 12)),
                      ]),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
