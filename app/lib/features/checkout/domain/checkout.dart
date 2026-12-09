/// Cart, online checkout (Razorpay) and order history.

class CheckoutOrder {
  const CheckoutOrder({
    required this.keyId,
    required this.razorpayOrderId,
    required this.amountPaise,
    required this.description,
    this.name = '',
    this.email = '',
    this.contact = '',
  });
  final String keyId;
  final String razorpayOrderId;
  final int amountPaise;
  final String description;
  final String name;
  final String email;
  final String contact;

  factory CheckoutOrder.fromMap(Map<String, dynamic> m) => CheckoutOrder(
        keyId: m['key_id'] as String,
        razorpayOrderId: m['razorpay_order_id'] as String,
        amountPaise: (m['amount_paise'] as num).toInt(),
        description: (m['description'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        email: (m['email'] as String?) ?? '',
        contact: (m['contact'] as String?) ?? '',
      );
}

sealed class PaymentOutcome {
  const PaymentOutcome();
}

class PaymentSucceeded extends PaymentOutcome {
  const PaymentSucceeded({required this.orderId, required this.paymentId, required this.signature});
  final String orderId;
  final String paymentId;
  final String signature;
}

class PaymentFailed extends PaymentOutcome {
  const PaymentFailed(this.message, {this.cancelled = false});
  final String message;
  final bool cancelled;
}

enum OrderStatus { created, paid, failed }

class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.createdAt,
    required this.status,
    required this.amountPaise,
    required this.courseIds,
    this.paymentId,
  });
  final String id;
  final DateTime createdAt;
  final OrderStatus status;
  final int amountPaise;
  final List<String> courseIds;
  final String? paymentId;

  num get amountInr => amountPaise / 100;

  factory OrderRecord.fromMap(Map<String, dynamic> m) => OrderRecord(
        id: m['id'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        status: OrderStatus.values.firstWhere((s) => s.name == m['status'], orElse: () => OrderStatus.created),
        amountPaise: (m['amount_paise'] as num).toInt(),
        courseIds: List<String>.from(m['course_ids'] as List),
        paymentId: m['provider_payment_id'] as String?,
      );
}

abstract interface class CartRepository {
  Future<List<String>> cartCourseIds();
  Future<void> add(String courseId);
  Future<void> remove(String courseId);
}

abstract interface class CheckoutRepository {
  /// Server computes the amount from course prices and creates the Razorpay order.
  Future<CheckoutOrder> createOrder(List<String> courseIds);

  /// Server verifies Razorpay's signature and enrolls the student.
  Future<void> verifyPayment(PaymentSucceeded payment);

  Future<List<OrderRecord>> myOrders();
}

/// Opens the payment sheet (Razorpay on Android).
abstract interface class PaymentGateway {
  Future<PaymentOutcome> pay(CheckoutOrder order);
}
