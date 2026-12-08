import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/purchase.dart';

class SupabasePurchaseRepository implements PurchaseRepository {
  SupabasePurchaseRepository(this._db);
  final SupabaseClient _db;

  static const _columns =
      'id, course_id, amount_inr, status, created_at, provider_ref, proof_path, student_note, admin_note, reviewed_at';

  String get _uid => _db.auth.currentUser!.id;

  @override
  Future<List<PurchaseRequest>> myRequests(String courseId) async {
    try {
      final rows = await _db
          .from('purchase_requests')
          .select(_columns)
          .eq('user_id', _uid)
          .eq('course_id', courseId)
          .order('created_at', ascending: false);
      return rows.map(PurchaseRequest.fromMap).toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<PurchaseRequest> submitManual({
    required String courseId,
    required String reference,
    PaymentProof? proof,
    String? note,
  }) async {
    try {
      String? proofPath;
      if (proof != null) {
        if (proof.bytes.lengthInBytes > PaymentProof.maxBytes) {
          throw const AppException('Screenshot must be under 5 MB.');
        }
        final ext = proof.extension.toLowerCase() == 'png' ? 'png' : 'jpeg';
        proofPath = '$_uid/${courseId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
        await _db.storage.from('payment-proofs').uploadBinary(
              proofPath,
              proof.bytes,
              fileOptions: FileOptions(contentType: 'image/$ext', upsert: false),
            );
      }
      final row = await _db
          .from('purchase_requests')
          .insert({
            'course_id': courseId,
            'provider_ref': PaymentReference.normalize(reference),
            'proof_path': proofPath,
            if (note != null && note.trim().isNotEmpty) 'student_note': note.trim(),
          })
          .select(_columns)
          .single();
      return PurchaseRequest.fromMap(row);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw const AppException(
            'A request is already under review for this course, or this reference was already used.');
      }
      if (e.message.contains('Already enrolled'))
        throw const AppException('You already have access to this course.');
      throw AppException.from(e);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> cancel(String requestId) async {
    try {
      await _db.rpc('cancel_purchase_request', params: {'p_request_id': requestId});
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
