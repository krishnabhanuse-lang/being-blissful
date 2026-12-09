import '../domain/checkout.dart';

/// In-memory cart and a simulated payment flow, used by the demo build and tests.
class InMemoryCartRepository implements CartRepository {
  final ids = <String>[];

  @override
  Future<List<String>> cartCourseIds() async => List.of(ids);
  @override
  Future<void> add(String courseId) async {
    if (!ids.contains(courseId)) ids.add(courseId);
  }

  @override
  Future<void> remove(String courseId) async => ids.remove(courseId);
}

class SimulatedCheckoutRepository implements CheckoutRepository {
  SimulatedCheckoutRepository({required this.cart, required this.priceOf, required this.onPaid});
  final InMemoryCartRepository cart;
  final num Function(String courseId) priceOf;
  final void Function(List<String> courseIds) onPaid;
  final orders = <OrderRecord>[];
  final _pending = <String, List<String>>{};
  int _seq = 0;

  @override
  Future<CheckoutOrder> createOrder(List<String> courseIds) async {
    final id = 'order_demo_${_seq++}';
    _pending[id] = List.of(courseIds);
    final paise = (courseIds.fold<num>(0, (s, c) => s + priceOf(c)) * 100).round();
    orders.insert(0, OrderRecord(id: id, createdAt: DateTime.now(), status: OrderStatus.created, amountPaise: paise, courseIds: courseIds));
    return CheckoutOrder(keyId: 'rzp_test_demo', razorpayOrderId: id, amountPaise: paise, description: 'Demo order');
  }

  @override
  Future<void> verifyPayment(PaymentSucceeded p) async {
    final ids = _pending.remove(p.orderId);
    if (ids == null) throw StateError('Unknown order');
    final i = orders.indexWhere((o) => o.id == p.orderId);
    final o = orders[i];
    orders[i] = OrderRecord(id: o.id, createdAt: o.createdAt, status: OrderStatus.paid, amountPaise: o.amountPaise,
        courseIds: o.courseIds, paymentId: p.paymentId);
    for (final c in ids) {
      cart.ids.remove(c);
    }
    onPaid(ids);
  }

  @override
  Future<List<OrderRecord>> myOrders() async => List.of(orders);
}

/// Pretends the student paid (or cancelled) without opening Razorpay.
class SimulatedPaymentGateway implements PaymentGateway {
  SimulatedPaymentGateway({this.succeed = true, this.delay = const Duration(milliseconds: 600)});
  bool succeed;
  final Duration delay;

  @override
  Future<PaymentOutcome> pay(CheckoutOrder order) async {
    await Future<void>.delayed(delay);
    return succeed
        ? PaymentSucceeded(orderId: order.razorpayOrderId, paymentId: 'pay_demo', signature: 'demo')
        : const PaymentFailed('Payment cancelled.', cancelled: true);
  }
}
