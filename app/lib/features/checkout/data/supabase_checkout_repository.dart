import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/checkout.dart';

class SupabaseCartRepository implements CartRepository {
  SupabaseCartRepository(this._db);
  final SupabaseClient _db;

  String get _uid => _db.auth.currentUser?.id ?? (throw const AppException('Please sign in again.'));

  @override
  Future<List<String>> cartCourseIds() async {
    try {
      final rows = await _db.from('cart_items').select('course_id').eq('user_id', _uid).order('added_at');
      return [for (final r in rows) r['course_id'] as String];
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> add(String courseId) async {
    try {
      await _db.from('cart_items').upsert({'course_id': courseId}, ignoreDuplicates: true);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> remove(String courseId) async {
    try {
      await _db.from('cart_items').delete().eq('user_id', _uid).eq('course_id', courseId);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

class SupabaseCheckoutRepository implements CheckoutRepository {
  SupabaseCheckoutRepository(this._db);
  final SupabaseClient _db;

  Future<Map<String, dynamic>> _call(String fn, Map<String, dynamic> body) async {
    try {
      final res = await _db.functions.invoke(fn, body: body);
      final data = res.data;
      if (data is Map && data['error'] != null) throw AppException(data['error'].toString());
      return Map<String, dynamic>.from(data as Map);
    } on FunctionException catch (e) {
      final details = e.details;
      final msg = details is Map && details['error'] != null ? details['error'].toString() : null;
      throw AppException(msg ?? 'Payment service is unavailable (${e.status}). Please try again.');
    } on AppException {
      rethrow;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<CheckoutOrder> createOrder(List<String> courseIds) async =>
      CheckoutOrder.fromMap(await _call('razorpay-create-order', {'course_ids': courseIds}));

  @override
  Future<void> verifyPayment(PaymentSucceeded p) async {
    await _call('razorpay-verify-payment', {
      'razorpay_order_id': p.orderId,
      'razorpay_payment_id': p.paymentId,
      'razorpay_signature': p.signature,
    });
  }

  @override
  Future<List<OrderRecord>> myOrders() async {
    try {
      final rows = await _db
          .from('payment_orders')
          .select('id, created_at, status, amount_paise, course_ids, provider_payment_id')
          .order('created_at', ascending: false)
          .limit(100);
      return [for (final r in rows) OrderRecord.fromMap(r)];
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
