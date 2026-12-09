import 'dart:async';

import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../domain/checkout.dart';

/// Razorpay Standard Checkout (UPI, cards, netbanking, wallets). Android only.
class RazorpayGateway implements PaymentGateway {
  @override
  Future<PaymentOutcome> pay(CheckoutOrder order) {
    final razorpay = Razorpay();
    final done = Completer<PaymentOutcome>();
    void finish(PaymentOutcome o) {
      if (!done.isCompleted) done.complete(o);
      razorpay.clear();
    }

    razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
      if (r.paymentId == null || r.orderId == null || r.signature == null) {
        finish(const PaymentFailed('Payment response was incomplete. If money was deducted, it will be refunded or unlocked automatically.'));
      } else {
        finish(PaymentSucceeded(orderId: r.orderId!, paymentId: r.paymentId!, signature: r.signature!));
      }
    });
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      final cancelled = r.code == Razorpay.PAYMENT_CANCELLED;
      finish(PaymentFailed(cancelled ? 'Payment cancelled.' : (r.message ?? 'Payment failed.'), cancelled: cancelled));
    });
    razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse r) {
      // The wallet app completes the payment; the server webhook unlocks the course.
      finish(PaymentFailed('Complete the payment in ${r.walletName ?? 'your wallet app'}. Your course unlocks automatically once it is paid.'));
    });

    razorpay.open({
      'key': order.keyId,
      'order_id': order.razorpayOrderId,
      'amount': order.amountPaise,
      'currency': 'INR',
      'name': 'BEING BLISSFUL™',
      'description': order.description,
      'prefill': {'name': order.name, 'email': order.email, 'contact': order.contact},
      'theme': {'color': '#D4AF37'},
      'retry': {'enabled': true, 'max_count': 3},
    });
    return done.future;
  }
}
