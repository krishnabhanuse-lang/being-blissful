import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/gold_button.dart';
import '../../courses/domain/course_models.dart';
import '../../courses/presentation/courses_providers.dart';
import '../domain/purchase.dart';
import 'purchase_providers.dart';

/// Lets a student pick a proof image. Overridable in tests.
final proofPickerProvider = Provider<Future<PaymentProof?> Function()>((ref) => () async {
      final file =
          await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 85);
      if (file == null) return null;
      return PaymentProof(bytes: await file.readAsBytes(), extension: file.name.split('.').last);
    });

class PurchaseScreen extends ConsumerWidget {
  const PurchaseScreen({super.key, required this.courseId});
  final String courseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogue = ref.watch(catalogueProvider);
    final requests = ref.watch(myPurchaseRequestsProvider(courseId));
    return Scaffold(
      appBar: AppBar(title: const Text('Unlock course')),
      body: AsyncValueView<List<CourseListItem>>(
        value: catalogue,
        onRetry: () => ref.invalidate(catalogueProvider),
        data: (courses) {
          final course = courses.where((c) => c.id == courseId).firstOrNull;
          if (course == null) return const Center(child: Text('This course is not available.'));
          return AsyncValueView<List<PurchaseRequest>>(
            value: requests,
            onRetry: () => ref.invalidate(myPurchaseRequestsProvider(courseId)),
            data: (list) => _Body(course: course, latest: latestRelevant(list)),
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.course, required this.latest});
  final CourseListItem course;
  final PurchaseRequest? latest;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(course.title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          course.accessDays != null ? '${course.accessDays} days of access' : 'Lifetime access',
          style: const TextStyle(color: AppColors.mistGrey),
        ),
        const SizedBox(height: 16),
        if (course.hasAccess)
          _EnrolledCard(courseId: course.id)
        else if (latest?.status == PurchaseStatus.pending)
          _PendingCard(request: latest!)
        else ...[
          if (latest?.status == PurchaseStatus.rejected) _RejectedBanner(request: latest!),
          _PaymentForm(course: course),
        ],
      ],
    );
  }
}

class _EnrolledCard extends StatelessWidget {
  const _EnrolledCard({required this.courseId});
  final String courseId;
  @override
  Widget build(BuildContext context) => _StatusCard(
        key: const Key('enrolledCard'),
        icon: Icons.verified,
        title: "You're enrolled",
        body: 'Your payment was verified. Enjoy the course!',
        action: GoldButton(label: 'Go to course', onPressed: () => context.go(Routes.course(courseId))),
      );
}

class _PendingCard extends ConsumerStatefulWidget {
  const _PendingCard({required this.request});
  final PurchaseRequest request;
  @override
  ConsumerState<_PendingCard> createState() => _PendingCardState();
}

class _PendingCardState extends ConsumerState<_PendingCard> {
  bool _busy = false;

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.deepInk,
        title: const Text('Cancel this request?'),
        content: const Text('Only cancel if you entered wrong details. You can submit again afterwards.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel request')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(purchaseRepositoryProvider).cancel(widget.request.id);
      ref.invalidate(myPurchaseRequestsProvider(widget.request.courseId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return _StatusCard(
      key: const Key('pendingCard'),
      icon: Icons.hourglass_top,
      title: 'Payment under review',
      body: 'We received your payment details on ${Fmt.weekdayTime(r.createdAt)}. '
          'You will get a notification as soon as the course is unlocked, usually within 24 hours.',
      details: [
        ('Amount', Fmt.inr(r.amountInr)),
        if (r.providerRef != null) ('Reference', r.providerRef!),
        ('Screenshot', r.proofPath != null ? 'Uploaded' : 'Not provided'),
      ],
      action: TextButton(
        key: const Key('cancelRequest'),
        onPressed: _busy ? null : _cancel,
        child: const Text('Cancel request'),
      ),
    );
  }
}

class _RejectedBanner extends StatelessWidget {
  const _RejectedBanner({required this.request});
  final PurchaseRequest request;
  @override
  Widget build(BuildContext context) => Container(
        key: const Key('rejectedBanner'),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Your last payment could not be verified',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.error)),
          if (request.adminNote != null) ...[const SizedBox(height: 4), Text(request.adminNote!)],
          const SizedBox(height: 4),
          const Text('Please check the details and submit again.',
              style: TextStyle(color: AppColors.mistGrey)),
        ]),
      );
}

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm({required this.course});
  final CourseListItem course;
  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  final _formKey = GlobalKey<FormState>();
  final _ref = TextEditingController();
  final _note = TextEditingController();
  PaymentProof? _proof;
  bool _proofMissing = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ref.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickProof() async {
    final p = await ref.read(proofPickerProvider)();
    if (p == null) return;
    if (p.bytes.lengthInBytes > PaymentProof.maxBytes) {
      setState(() => _error = 'Screenshot must be under 5 MB.');
      return;
    }
    setState(() {
      _proof = p;
      _proofMissing = false;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final valid = _formKey.currentState!.validate();
    setState(() => _proofMissing = _proof == null);
    if (!valid || _proof == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(purchaseRepositoryProvider).submitManual(
            courseId: widget.course.id,
            reference: _ref.text,
            proof: _proof,
            note: _note.text,
          );
      ref.invalidate(myPurchaseRequestsProvider(widget.course.id));
      ref.invalidate(courseDetailProvider(widget.course.id));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Submitted! We will verify your payment soon.')));
      }
    } catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.course;
    final instructions = (c.paymentInstructions?.trim().isNotEmpty ?? false)
        ? c.paymentInstructions!.trim()
        : 'Payment details will be shared by the BEING BLISSFUL™ team. Please message support.';
    return Form(
      key: _formKey,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Step(
          number: 1,
          title: 'Pay ${Fmt.inr(c.priceInr)}',
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.deepInk,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.royalGold.withValues(alpha: 0.35)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText(instructions,
                  key: const Key('paymentInstructions'), style: const TextStyle(height: 1.5)),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: instructions));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
                  },
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Copy'),
                ),
              ),
            ]),
          ),
        ),
        _Step(
          number: 2,
          title: 'Enter the payment reference',
          child: TextFormField(
            key: const Key('utrField'),
            controller: _ref,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: 'UTR / transaction ID',
              helperText: 'Find it in your UPI app or bank SMS',
            ),
            validator: PaymentReference.validate,
          ),
        ),
        _Step(
          number: 3,
          title: 'Upload the payment screenshot',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(
              key: const Key('pickProof'),
              onPressed: _busy ? null : _pickProof,
              icon: Icon(_proof == null ? Icons.upload_file : Icons.check_circle),
              label: Text(_proof == null ? 'Choose screenshot' : 'Screenshot selected · change'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.champagne,
                side: BorderSide(color: _proofMissing ? AppColors.error : AppColors.royalGold),
                minimumSize: const Size.fromHeight(48),
              ),
            ),
            if (_proof != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(Uint8List.fromList(_proof!.bytes),
                    height: 160, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              ),
            ],
            if (_proofMissing)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Please add the payment screenshot', style: TextStyle(color: AppColors.error)),
              ),
          ]),
        ),
        _Step(
          number: 4,
          title: 'Anything we should know? (optional)',
          child: TextFormField(
            controller: _note,
            maxLines: 2,
            maxLength: 500,
            decoration: const InputDecoration(hintText: 'e.g. paid from my spouse\'s account'),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!,
                key: const Key('purchaseError'), style: const TextStyle(color: AppColors.error)),
          ),
        GoldButton(
            key: const Key('submitPayment'),
            label: 'Submit for verification',
            loading: _busy,
            onPressed: _submit),
        const SizedBox(height: 12),
        const Text(
          'Course access is unlocked after our team verifies your payment.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.mistGrey, fontSize: 12),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.child});
  final int number;
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: AppColors.royalGold,
              child: Text('$number',
                  style: const TextStyle(
                      color: AppColors.midnightNavy, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard(
      {super.key,
      required this.icon,
      required this.title,
      required this.body,
      this.details = const [],
      this.action});
  final IconData icon;
  final String title;
  final String body;
  final List<(String, String)> details;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(icon, color: AppColors.royalGold, size: 40),
            const SizedBox(height: 10),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(body,
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.mistGrey, height: 1.4)),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final (k, v) in details)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Text(k, style: const TextStyle(color: AppColors.mistGrey)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(v,
                            textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
                  ]),
                ),
            ],
            if (action != null) ...[const SizedBox(height: 14), action!],
          ]),
        ),
      );
}
