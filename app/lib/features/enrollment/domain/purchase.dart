import 'dart:typed_data';

enum PurchaseStatus { pending, approved, rejected, cancelled }

/// How the student pays. Only manual verification exists today; Razorpay is
/// added later as another method that ends in the same server-side enrollment.
enum PaymentMethod { manual, razorpay }

class PurchaseRequest {
  const PurchaseRequest({
    required this.id,
    required this.courseId,
    required this.amountInr,
    required this.status,
    required this.createdAt,
    this.providerRef,
    this.proofPath,
    this.studentNote,
    this.adminNote,
    this.reviewedAt,
  });

  final String id;
  final String courseId;
  final num amountInr;
  final PurchaseStatus status;
  final DateTime createdAt;
  final String? providerRef;
  final String? proofPath;
  final String? studentNote;
  final String? adminNote;
  final DateTime? reviewedAt;

  factory PurchaseRequest.fromMap(Map<String, dynamic> m) => PurchaseRequest(
        id: m['id'] as String,
        courseId: m['course_id'] as String,
        amountInr: (m['amount_inr'] as num?) ?? 0,
        status: PurchaseStatus.values.byName(m['status'] as String),
        createdAt: DateTime.parse(m['created_at'] as String),
        providerRef: m['provider_ref'] as String?,
        proofPath: m['proof_path'] as String?,
        studentNote: m['student_note'] as String?,
        adminNote: m['admin_note'] as String?,
        reviewedAt: m['reviewed_at'] == null ? null : DateTime.parse(m['reviewed_at'] as String),
      );
}

/// Validation for the payment reference (UPI UTR / bank transaction id).
abstract final class PaymentReference {
  static final _re = RegExp(r'^[A-Za-z0-9]{6,35}$');

  static String normalize(String input) => input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  static String? validate(String? input) {
    final v = normalize(input ?? '');
    if (v.isEmpty) return 'Enter the UTR / transaction reference';
    if (!_re.hasMatch(v)) return 'Use 6–35 letters or numbers (UPI UTR is usually 12 digits)';
    return null;
  }
}

class PaymentProof {
  const PaymentProof({required this.bytes, required this.extension});
  final Uint8List bytes;
  final String extension;

  static const maxBytes = 5 * 1024 * 1024;
}

abstract interface class PurchaseRepository {
  /// The student's requests for a course, newest first.
  Future<List<PurchaseRequest>> myRequests(String courseId);

  /// Uploads the proof (if any) and creates a pending manual request.
  /// The amount is always taken from the course on the server.
  Future<PurchaseRequest> submitManual({
    required String courseId,
    required String reference,
    PaymentProof? proof,
    String? note,
  });

  Future<void> cancel(String requestId);
}
